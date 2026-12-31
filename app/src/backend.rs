//! The QObject QML talks to. Requests go to the engine as JSON and replies come
//! back as JSON strings through the `reply` signal, keeping the Rust/C++ boundary small.
#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qproperty(QString, engine_state, cxx_name = "engineState")]
        #[qproperty(QString, status)]
        type Backend = super::BackendRust;

        /// Reply to `call(tag, ...)`.
        #[qsignal]
        fn reply(self: Pin<&mut Backend>, tag: QString, ok: bool, data: QString);

        /// Send a raw engine request; the answer arrives through `reply` with the same tag.
        #[qinvokable]
        fn call(self: Pin<&mut Backend>, tag: &QString, request: &QString);

        /// Make sure the engine runs (and is signed in). Updates `engineState`.
        #[qinvokable]
        #[cxx_name = "startEngine"]
        fn start_engine(self: Pin<&mut Backend>);

        /// Open the Spotify sign-in page in the browser.
        #[qinvokable]
        #[cxx_name = "signIn"]
        fn sign_in(self: Pin<&mut Backend>);

        /// Restart the engine (after sign-in, or if it stopped responding).
        #[qinvokable]
        #[cxx_name = "restartEngine"]
        fn restart_engine(self: Pin<&mut Backend>);

        /// Sign out: stop the engine and remove the cached login.
        #[qinvokable]
        #[cxx_name = "signOut"]
        fn sign_out(self: Pin<&mut Backend>);

        /// Stop the engine (music stops). Called on quit when "keep playing" is off.
        #[qinvokable]
        #[cxx_name = "stopEngine"]
        fn stop_engine(self: Pin<&mut Backend>);

        /// The window was closed: stop the engine and end this process at once.
        #[qinvokable]
        #[cxx_name = "quitApp"]
        fn quit_app(self: Pin<&mut Backend>);

        /// Spotify playback settings (engine app.toml [device]) as JSON.
        #[qinvokable]
        #[cxx_name = "deviceSettings"]
        fn device_settings(self: &Backend) -> QString;

        /// Change one playback setting; it applies after `restartEngine()`.
        #[qinvokable]
        #[cxx_name = "setDeviceSetting"]
        fn set_device_setting(self: Pin<&mut Backend>, key: &QString, json_value: &QString);

        /// This build's version, e.g. "0.2.0".
        #[qinvokable]
        #[cxx_name = "appVersion"]
        fn app_version(self: &Backend) -> QString;

        /// GET a URL (GitHub release info); the body arrives through `reply`.
        #[qinvokable]
        fn fetch(self: Pin<&mut Backend>, tag: &QString, url: &QString);

        /// File name of this platform's package in release `version`.
        #[qinvokable]
        #[cxx_name = "updateAssetName"]
        fn update_asset_name(self: &Backend, version: &QString) -> QString;

        /// File name of this platform's checksum list in a release.
        #[qinvokable]
        #[cxx_name = "updateSumsName"]
        fn update_sums_name(self: &Backend) -> QString;

        /// Download, verify and install an update; result through `reply`.
        #[qinvokable]
        #[cxx_name = "installUpdate"]
        fn install_update(self: Pin<&mut Backend>, tag: &QString, asset_url: &QString, sums_url: &QString, asset: &QString);

        /// Start a fresh copy of the app (after an update); QML then quits.
        #[qinvokable]
        fn relaunch(self: &Backend);

        /// "linux" or "windows", for platform-specific wording in QML.
        #[qinvokable]
        fn platform(self: &Backend) -> QString;

        /// Turn the Discord "Listening to" status on or off (the engine reads it).
        #[qinvokable]
        #[cxx_name = "setDiscord"]
        fn set_discord(self: Pin<&mut Backend>, on: bool);
    }

    impl cxx_qt::Threading for Backend {}
}

use crate::engine;
use core::pin::Pin;
use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use std::sync::mpsc::{Sender, channel};
use std::sync::{Arc, Mutex};
use std::time::Duration;

type Job = Box<dyn FnOnce() + Send>;

pub struct BackendRust {
    engine_state: QString,
    status: QString,
    jobs: Sender<Job>,
}

impl Default for BackendRust {
    fn default() -> Self {
        // A few worker threads handle engine requests so a slow library fetch
        // does not hold up playback updates.
        let (tx, rx) = channel::<Job>();
        let rx = Arc::new(Mutex::new(rx));
        for _ in 0..4 {
            let rx = rx.clone();
            std::thread::spawn(move || {
                loop {
                    let job = { rx.lock().unwrap().recv() };
                    match job {
                        Ok(j) => j(),
                        Err(_) => break,
                    }
                }
            });
        }
        Self { engine_state: QString::from("starting"), status: QString::default(), jobs: tx }
    }
}

fn timeout_for(req: &str) -> Duration {
    if req.contains("\"Vis\"") || req.contains("\"Playback\":{\"Get") {
        Duration::from_millis(800)
    } else if req.contains("\"Key\":\"Playback\"") {
        Duration::from_secs(4)
    } else {
        Duration::from_secs(45)
    }
}

impl qobject::Backend {
    fn set_state(qt: &cxx_qt::CxxQtThread<qobject::Backend>, state: &'static str, status: String) {
        let _ = qt.queue(move |mut b| {
            b.as_mut().set_engine_state(QString::from(state));
            b.as_mut().set_status(QString::from(&status));
        });
    }

    fn call(self: Pin<&mut Self>, tag: &QString, request: &QString) {
        let qt = self.qt_thread();
        let tag = tag.to_string();
        let req = request.to_string();
        let _ = self.rust().jobs.send(Box::new(move || {
            let res = engine::request(&req, timeout_for(&req));
            let down = matches!(&res, Err(e) if e == "engine-down");
            let _ = qt.queue(move |mut b| {
                let (ok, data) = match res {
                    Ok(d) => (true, d),
                    Err(e) => (false, e),
                };
                if down && b.engine_state().to_string() == "ready" {
                    b.as_mut().set_engine_state(QString::from("stopped"));
                }
                b.as_mut().reply(QString::from(&tag), ok, QString::from(&data));
            });
        }));
    }

    fn start_engine(self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            engine::ensure_config();
            if !engine::engine_bin().exists() {
                Self::set_state(&qt, "error", format!("Playback engine not found at {}", engine::engine_bin().display()));
                return;
            }
            if !engine::logged_in() {
                Self::set_state(&qt, "signin", "Sign in to Spotify to start.".into());
                return;
            }
            if !engine::ping() {
                Self::set_state(&qt, "starting", "Starting the player engine...".into());
                if let Err(e) = engine::start_daemon() {
                    Self::set_state(&qt, "error", format!("Could not start the engine: {e}"));
                    return;
                }
                let mut up = false;
                for _ in 0..40 {
                    std::thread::sleep(Duration::from_millis(250));
                    if engine::ping() {
                        up = true;
                        break;
                    }
                }
                if !up {
                    Self::set_state(&qt, "error", "The engine did not start. Its log is in the engine-cache folder.".into());
                    return;
                }
            }
            Self::set_state(&qt, "ready", String::new());
        });
    }

    fn sign_in(self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            engine::ensure_config();
            engine::stop_daemon();
            engine::stop_authenticate();
            Self::set_state(&qt, "authenticating", "Your browser opened the Spotify sign-in page. Sign in there, then come back here.".into());
            match engine::spawn_authenticate() {
                Err(e) => Self::set_state(&qt, "error", format!("Could not start sign-in: {e}")),
                Ok(child) => {
                    let out = child.wait_with_output();
                    if engine::logged_in() {
                        Self::set_state(&qt, "starting", "Signed in. Starting...".into());
                        let _ = qt.queue(|b| b.start_engine());
                    } else {
                        let msg = out
                            .ok()
                            .map(|o| String::from_utf8_lossy(&o.stderr).lines().last().unwrap_or("").to_string())
                            .unwrap_or_default();
                        Self::set_state(&qt, "signin", format!("Sign-in did not finish. {msg}"));
                    }
                }
            }
        });
    }

    fn restart_engine(self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            engine::stop_daemon();
            std::thread::sleep(Duration::from_millis(600));
            let _ = qt.queue(|b| b.start_engine());
        });
    }

    fn sign_out(self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            engine::stop_daemon();
            let c = engine::cache_dir();
            let _ = std::fs::remove_file(c.join("credentials.json"));
            if let Ok(rd) = std::fs::read_dir(&c) {
                for e in rd.flatten() {
                    if e.file_name().to_string_lossy().ends_with("_token.json") {
                        let _ = std::fs::remove_file(e.path());
                    }
                }
            }
            Self::set_state(&qt, "signin", "Signed out.".into());
        });
    }

    fn stop_engine(self: Pin<&mut Self>) {
        engine::stop_daemon();
    }

    fn quit_app(self: Pin<&mut Self>) {
        engine::stop_daemon();
        engine::end_this_process();
    }

    fn device_settings(&self) -> QString {
        QString::from(engine::device_settings().as_str())
    }

    fn set_device_setting(self: Pin<&mut Self>, key: &QString, json_value: &QString) {
        engine::set_device_setting(&key.to_string(), &json_value.to_string());
    }

    fn app_version(&self) -> QString {
        QString::from(crate::update::VERSION)
    }

    fn fetch(self: Pin<&mut Self>, tag: &QString, url: &QString) {
        let qt = self.qt_thread();
        let (tag, url) = (tag.to_string(), url.to_string());
        std::thread::spawn(move || {
            let res = crate::update::fetch(&url);
            let _ = qt.queue(move |mut b| {
                let (ok, data) = match res {
                    Ok(d) => (true, d),
                    Err(e) => (false, e),
                };
                b.as_mut().reply(QString::from(&tag), ok, QString::from(&data));
            });
        });
    }

    fn update_asset_name(&self, version: &QString) -> QString {
        QString::from(crate::update::asset_name(&version.to_string()).as_str())
    }

    fn update_sums_name(&self) -> QString {
        QString::from(crate::update::sums_name())
    }

    fn install_update(self: Pin<&mut Self>, tag: &QString, asset_url: &QString, sums_url: &QString, asset: &QString) {
        let qt = self.qt_thread();
        let (tag, a, s, n) = (tag.to_string(), asset_url.to_string(), sums_url.to_string(), asset.to_string());
        std::thread::spawn(move || {
            let res = crate::update::install(&a, &s, &n);
            let _ = qt.queue(move |mut b| {
                let (ok, msg) = match res {
                    Ok(()) => (true, String::new()),
                    Err(e) => (false, e),
                };
                b.as_mut().reply(QString::from(&tag), ok, QString::from(&msg));
            });
        });
    }

    fn relaunch(&self) {
        crate::update::relaunch();
    }

    fn platform(&self) -> QString {
        QString::from(std::env::consts::OS)
    }

    fn set_discord(self: Pin<&mut Self>, on: bool) {
        let flag = engine::config_dir().join("discord-off");
        if on {
            let _ = std::fs::remove_file(flag);
        } else {
            let _ = std::fs::write(flag, b"");
        }
    }
}

// wmpotify-native: on Windows, give the engine its icon and version
// information (Properties > Details).
fn main() {
    println!("cargo:rerun-if-changed=../packaging/windows/wmpotify-native-engine.rc");
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("windows") {
        embed_resource::compile("../packaging/windows/wmpotify-native-engine.rc", embed_resource::NONE)
            .manifest_optional()
            .unwrap();
    }
}

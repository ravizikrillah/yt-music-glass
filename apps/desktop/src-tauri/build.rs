fn main() {
    tauri_build::try_build(
        tauri_build::Attributes::new().app_manifest(
            tauri_build::AppManifest::new().commands(&[
                "ytmg_get_state",
                "ytmg_bridge_event",
                "ytmg_command",
            ]),
        ),
    )
    .expect("failed to run tauri-build");
}

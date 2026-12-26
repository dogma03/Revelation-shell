use std::{fs, os::unix::fs::symlink, process::Command};

#[test]
fn linked_gallery_matches_the_saved_wallpaper() {
    let home = std::env::temp_dir().join(format!("kiroshi-test-gallery-{}", std::process::id()));
    fs::create_dir(&home).unwrap();
    let real = home.join("photos");
    let linked = home.join("Wallpapers");
    fs::create_dir(&real).unwrap();
    symlink(&real, &linked).unwrap();
    let original = real.join("sky.png");
    fs::write(&original, b"").unwrap();
    symlink(&original, real.join("alias.png")).unwrap();
    let output = Command::new(env!("CARGO_BIN_EXE_kiroshi-wallpaper-list"))
        .arg(&linked)
        .arg("--cached-thumbnails")
        .env("XDG_CACHE_HOME", &home)
        .output()
        .unwrap();
    let expected = kiroshi_calc::quote_json(&original.canonicalize().unwrap().to_string_lossy());
    fs::remove_dir_all(home).unwrap();

    assert!(output.status.success());
    assert_eq!(
        String::from_utf8(output.stdout).unwrap().trim(),
        format!(r#"{{"files":[{expected}],"previews":{{}}}}"#)
    );
}

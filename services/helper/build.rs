fn main() {
    let core_sha256 = std::env::var("CORE_SHA256").unwrap_or_default();
    let core_name = std::env::var("CORE_NAME").unwrap_or_else(|_| "FlClashCore.exe".to_string());
    println!("cargo:rustc-env=CORE_SHA256={}", core_sha256);
    println!("cargo:rustc-env=CORE_NAME={}", core_name);
    println!("cargo:rerun-if-env-changed=CORE_SHA256");
    println!("cargo:rerun-if-env-changed=CORE_NAME");
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("windows") {
        let mut resource = winresource::WindowsResource::new();
        resource.set("CompanyName", "Quartz");
        resource.set("ProductName", "Quartz");
        resource.set("FileDescription", "Quartz Helper Service");
        resource.set("InternalName", "FlClashHelperService");
        resource.set("OriginalFilename", "FlClashHelperService.exe");
        resource.set("LegalCopyright", "Copyright (C) Quartz contributors. GPL-3.0.");
        if let Err(error) = resource.compile() {
            println!("cargo:warning=no version info embedded: {error}");
        }
    }
}

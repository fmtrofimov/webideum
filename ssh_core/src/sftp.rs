use serde::Serialize;
use ssh2::Sftp;
use std::io::Read;

#[derive(Serialize)]
pub struct FileEntry {
    pub name: String,
    pub path: String,
    pub file_type: String,
    pub size: i64,
    pub mtime: i64,
}

pub fn list_dir(sftp: &Sftp, path: &str) -> Result<Vec<FileEntry>, String> {
    let entries = sftp
        .readdir(std::path::Path::new(path))
        .map_err(|e| format!("Readdir failed: {}", e))?;

    let mut files = Vec::new();
    for (entry_path, stat) in entries {
        let name = entry_path
            .file_name()
            .unwrap_or_default()
            .to_string_lossy()
            .to_string();

        let file_type = if stat.is_dir() {
            "directory"
        } else if stat.is_file() {
            "file"
        } else {
            "other"
        };

        files.push(FileEntry {
            name,
            path: entry_path.to_string_lossy().to_string(),
            file_type: file_type.to_string(),
            size: stat.size.unwrap_or(0) as i64,
            mtime: stat.mtime.unwrap_or(0) as i64,
        });
    }

    files.sort_by(|a, b| {
        let a_is_dir = a.file_type == "directory";
        let b_is_dir = b.file_type == "directory";
        if a_is_dir != b_is_dir {
            b_is_dir.cmp(&a_is_dir)
        } else {
            a.name.cmp(&b.name)
        }
    });

    Ok(files)
}

pub fn read_file(sftp: &Sftp, path: &str) -> Result<String, String> {
    let mut file = sftp
        .open(std::path::Path::new(path))
        .map_err(|e| format!("Open file failed: {}", e))?;

    let mut contents = String::new();
    file.read_to_string(&mut contents)
        .map_err(|e| format!("Read file failed: {}", e))?;

    Ok(contents)
}

pub fn write_file(sftp: &Sftp, path: &str, content: &str) -> Result<(), String> {
    use std::io::Write;

    let mut file = sftp
        .create(std::path::Path::new(path))
        .map_err(|e| format!("Create file failed: {}", e))?;

    file.write_all(content.as_bytes())
        .map_err(|e| format!("Write file failed: {}", e))?;

    Ok(())
}

pub fn create_dir(sftp: &Sftp, path: &str) -> Result<(), String> {
    sftp.mkdir(std::path::Path::new(path), 0o755)
        .map_err(|e| format!("Mkdir failed: {}", e))
}

pub fn rename(sftp: &Sftp, old_path: &str, new_path: &str) -> Result<(), String> {
    sftp.rename(
        std::path::Path::new(old_path),
        std::path::Path::new(new_path),
        None,
    )
    .map_err(|e| format!("Rename failed: {}", e))
}

pub fn remove(sftp: &Sftp, path: &str) -> Result<(), String> {
    let p = std::path::Path::new(path);
    // Try as file first, then as directory
    if sftp.unlink(p).is_ok() {
        return Ok(());
    }
    sftp.rmdir(p)
        .map_err(|e| format!("Remove failed: {}", e))
}

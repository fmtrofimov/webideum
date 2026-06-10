use crate::sftp;
use crate::ssh::SshConnection;
use lazy_static::lazy_static;
use serde_json;
use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::sync::Mutex;

lazy_static! {
    static ref CONNECTIONS: Mutex<Vec<Option<SshConnection>>> = Mutex::new(Vec::new());
}

fn next_id() -> i64 {
    let mut pool = CONNECTIONS.lock().unwrap();
    let id = pool.len() as i64;
    pool.push(None);
    id
}

fn c_str_to_string(ptr: *const c_char) -> Result<String, String> {
    if ptr.is_null() {
        return Err("Null pointer".to_string());
    }
    unsafe { CStr::from_ptr(ptr) }
        .to_str()
        .map(|s| s.to_string())
        .map_err(|e| format!("UTF-8 error: {}", e))
}

fn string_to_c_str(s: String) -> *mut c_char {
    CString::new(s)
        .unwrap_or_default()
        .into_raw()
}

fn result_to_json<T: serde::Serialize>(result: Result<T, String>) -> *mut c_char {
    let payload = match result {
        Ok(val) => serde_json::json!({ "ok": true, "data": val }),
        Err(err) => serde_json::json!({ "ok": false, "error": err }),
    };
    string_to_c_str(payload.to_string())
}

fn with_conn<F, R>(session_id: i64, f: F) -> Result<R, String>
where
    F: FnOnce(&SshConnection) -> Result<R, String>,
{
    let pool = CONNECTIONS.lock().unwrap();
    let id = session_id as usize;
    if id >= pool.len() {
        return Err("Invalid session ID".to_string());
    }
    match &pool[id] {
        Some(conn) => f(conn),
        None => Err("Session not found".to_string()),
    }
}

fn with_conn_mut<F, R>(session_id: i64, f: F) -> Result<R, String>
where
    F: FnOnce(&mut SshConnection) -> Result<R, String>,
{
    let mut pool = CONNECTIONS.lock().unwrap();
    let id = session_id as usize;
    if id >= pool.len() {
        return Err("Invalid session ID".to_string());
    }
    match &mut pool[id] {
        Some(conn) => f(conn),
        None => Err("Session not found".to_string()),
    }
}

#[no_mangle]
pub extern "C" fn ideum_connect(
    host: *const c_char,
    port: u16,
    user: *const c_char,
    auth_type: u8,
    creds: *const c_char,
) -> i64 {
    let host = match c_str_to_string(host) {
        Ok(h) => h,
        Err(_) => return -1,
    };
    let user = match c_str_to_string(user) {
        Ok(u) => u,
        Err(_) => return -1,
    };
    let creds_str = c_str_to_string(creds).ok();

    let connection = match auth_type {
        0 => SshConnection::connect(&host, port, &user, creds_str.as_deref(), None),
        1 => SshConnection::connect(&host, port, &user, None, creds_str.as_deref()),
        _ => SshConnection::connect(&host, port, &user, None, None),
    };

    match connection {
        Ok(conn) => {
            let id = next_id();
            let mut pool = CONNECTIONS.lock().unwrap();
            pool[id as usize] = Some(conn);
            id
        }
        Err(_) => -1,
    }
}

#[no_mangle]
pub extern "C" fn ideum_list_dir(
    session_id: i64,
    path: *const c_char,
) -> *mut c_char {
    let path = match c_str_to_string(path) {
        Ok(p) => p,
        Err(e) => return result_to_json::<()>(Err(e)),
    };

    let result = with_conn(session_id, |conn| {
        let sftp = conn.session.sftp().map_err(|e| format!("SFTP init failed: {}", e))?;
        sftp::list_dir(&sftp, &path)
    });

    result_to_json(result)
}

#[no_mangle]
pub extern "C" fn ideum_read_file(
    session_id: i64,
    path: *const c_char,
) -> *mut c_char {
    let path = match c_str_to_string(path) {
        Ok(p) => p,
        Err(e) => return result_to_json::<()>(Err(e)),
    };

    let result = with_conn(session_id, |conn| {
        let sftp = conn.session.sftp().map_err(|e| format!("SFTP init failed: {}", e))?;
        sftp::read_file(&sftp, &path)
    });

    result_to_json(result)
}

#[no_mangle]
pub extern "C" fn ideum_write_file(
    session_id: i64,
    path: *const c_char,
    content: *const c_char,
) -> bool {
    let path = match c_str_to_string(path) {
        Ok(p) => p,
        Err(_) => return false,
    };
    let content = match c_str_to_string(content) {
        Ok(c) => c,
        Err(_) => return false,
    };

    let result = with_conn_mut(session_id, |conn| {
        let sftp = conn.session.sftp().map_err(|e| format!("SFTP init failed: {}", e))?;
        sftp::write_file(&sftp, &path, &content)
    });

    result.is_ok()
}

#[no_mangle]
pub extern "C" fn ideum_disconnect(session_id: i64) {
    let mut pool = CONNECTIONS.lock().unwrap();
    if session_id >= 0 && (session_id as usize) < pool.len() {
        pool[session_id as usize] = None;
    }
}

#[no_mangle]
pub extern "C" fn ideum_free_string(s: *mut c_char) {
    if !s.is_null() {
        unsafe {
            let _ = CString::from_raw(s);
        }
    }
}

#[no_mangle]
pub extern "C" fn ideum_create_dir(
    session_id: i64,
    path: *const c_char,
) -> bool {
    let path = match c_str_to_string(path) {
        Ok(p) => p,
        Err(_) => return false,
    };
    with_conn(session_id, |conn| {
        let sftp = conn.session.sftp().map_err(|e| format!("SFTP init failed: {}", e))?;
        sftp::create_dir(&sftp, &path)
    })
    .is_ok()
}

#[no_mangle]
pub extern "C" fn ideum_rename(
    session_id: i64,
    old_path: *const c_char,
    new_path: *const c_char,
) -> bool {
    let old = match c_str_to_string(old_path) {
        Ok(p) => p,
        Err(_) => return false,
    };
    let new = match c_str_to_string(new_path) {
        Ok(p) => p,
        Err(_) => return false,
    };
    with_conn(session_id, |conn| {
        let sftp = conn.session.sftp().map_err(|e| format!("SFTP init failed: {}", e))?;
        sftp::rename(&sftp, &old, &new)
    })
    .is_ok()
}

#[no_mangle]
pub extern "C" fn ideum_remove(
    session_id: i64,
    path: *const c_char,
) -> bool {
    let path = match c_str_to_string(path) {
        Ok(p) => p,
        Err(_) => return false,
    };
    with_conn(session_id, |conn| {
        let sftp = conn.session.sftp().map_err(|e| format!("SFTP init failed: {}", e))?;
        sftp::remove(&sftp, &path)
    })
    .is_ok()
}

#[no_mangle]
pub extern "C" fn ideum_last_error() -> *mut c_char {
    string_to_c_str(String::new())
}

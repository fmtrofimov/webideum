use ssh2::Session;
use std::io::Read;
use std::net::TcpStream;

pub struct SshConnection {
    pub session: Session,
    pub host: String,
    pub port: u16,
    pub user: String,
}

impl SshConnection {
    pub fn connect(
        host: &str,
        port: u16,
        user: &str,
        password: Option<&str>,
        private_key: Option<&str>,
    ) -> Result<Self, String> {
        let addr = format!("{}:{}", host, port);
        let tcp = TcpStream::connect(&addr)
            .map_err(|e| format!("TCP connect failed: {}", e))?;

        let mut session = Session::new()
            .map_err(|e| format!("Session creation failed: {}", e))?;

        session.set_tcp_stream(tcp);
        session.handshake()
            .map_err(|e| format!("Handshake failed: {}", e))?;

        if let Some(pwd) = password {
            session
                .userauth_password(user, pwd)
                .map_err(|e| format!("Password auth failed: {}", e))?;
        } else if let Some(key) = private_key {
            session
                .userauth_pubkey_file(user, None, std::path::Path::new(key), None)
                .map_err(|e| format!("Key auth failed: {}", e))?;
        } else {
            session
                .userauth_agent(user)
                .map_err(|e| format!("Agent auth failed: {}", e))?;
        }

        if !session.authenticated() {
            return Err("Not authenticated".to_string());
        }

        Ok(SshConnection {
            session,
            host: host.to_string(),
            port,
            user: user.to_string(),
        })
    }

    pub fn exec(&self, command: &str) -> Result<String, String> {
        let mut channel = self
            .session
            .channel_session()
            .map_err(|e| format!("Channel open failed: {}", e))?;

        channel
            .exec(command)
            .map_err(|e| format!("Exec failed: {}", e))?;

        let mut output = String::new();
        channel
            .read_to_string(&mut output)
            .map_err(|e| format!("Read failed: {}", e))?;

        channel
            .wait_close()
            .map_err(|e| format!("Wait close failed: {}", e))?;

        Ok(output)
    }
}

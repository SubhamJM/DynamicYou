use std::{
    env,
    io::{self, Read, Write},
    os::unix::net::UnixStream,
    time::Duration,
};

use anyhow::{Context, Result, bail};
use serde::Deserialize;
use serde_json::Value;

pub fn connect() -> Result<UnixStream> {
    let path = env::var_os("SWAYSOCK").context("SWAYSOCK is unset")?;
    UnixStream::connect(path).context("connect to Sway IPC")
}

fn send(socket: &mut UnixStream, message_type: u32, message: &str) -> Result<()> {
    let mut request = Vec::with_capacity(14 + message.len());
    request.extend_from_slice(b"i3-ipc");
    request.extend_from_slice(&u32::try_from(message.len())?.to_le_bytes());
    request.extend_from_slice(&message_type.to_le_bytes());
    request.extend_from_slice(message.as_bytes());
    socket.write_all(&request)?;
    Ok(())
}

pub fn receive(socket: &mut UnixStream) -> Result<(u32, Value)> {
    let mut header = [0; 14];
    socket.read_exact(&mut header)?;
    if &header[..6] != b"i3-ipc" {
        bail!("invalid Sway IPC header");
    }
    let length = u32::from_le_bytes(header[6..10].try_into()?);
    if length > 32 * 1024 * 1024 {
        bail!("Sway IPC reply is too large");
    }
    let kind = u32::from_le_bytes(header[10..14].try_into()?);
    let mut body = vec![0; length as usize];
    socket.read_exact(&mut body)?;
    Ok((kind, serde_json::from_slice(&body)?))
}

fn query(message_type: u32, message: &str) -> Result<Value> {
    let mut socket = connect()?;
    socket.set_read_timeout(Some(Duration::from_secs(2)))?;
    socket.set_write_timeout(Some(Duration::from_secs(2)))?;
    send(&mut socket, message_type, message)?;
    let (_, reply) = receive(&mut socket)?;
    Ok(reply)
}

pub fn subscribe() -> Result<UnixStream> {
    let mut socket = connect()?;
    socket.set_write_timeout(Some(Duration::from_secs(2)))?;
    socket.set_read_timeout(Some(Duration::from_secs(2)))?;
    send(
        &mut socket,
        2,
        r#"["workspace","output","shutdown","tick"]"#,
    )?;
    if receive(&mut socket)?.1["success"] != true {
        bail!("Sway refused the IPC subscription");
    }
    socket.set_read_timeout(None)?;
    Ok(socket)
}

pub const REFRESH_TICK: &str = "zenith-status-refresh";
pub const POWER_TICK: &str = "zenith-toggle-power";

pub fn refresh_status() {
    let _ = query(10, REFRESH_TICK);
}

pub fn command(command: &str) -> Result<()> {
    let reply = query(0, command)?;
    if reply
        .as_array()
        .is_some_and(|items| items.iter().all(|item| item["success"] == true))
    {
        return Ok(());
    }
    Err(io::Error::other(format!("Sway command failed: {reply}")).into())
}

#[derive(Deserialize, PartialEq, Eq)]
pub struct Workspace {
    pub name: String,
    pub num: i32,
    pub focused: bool,
    pub visible: bool,
    pub urgent: bool,
}

pub fn workspaces() -> Result<Vec<Workspace>> {
    let mut workspaces: Vec<Workspace> = serde_json::from_value(query(1, "")?)?;
    workspaces.sort_by(|left, right| (left.num, &left.name).cmp(&(right.num, &right.name)));
    Ok(workspaces)
}

pub fn focus(name: &str) -> Result<()> {
    command(&format!("workspace {}", serde_json::to_string(name)?))
}

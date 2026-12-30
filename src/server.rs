use crate::segment;
use jieba_rs::Jieba;
use std::{
    fs::{self, DirBuilder, File, TryLockError},
    io::{self, BufRead, BufReader, Write},
    os::unix::{
        fs::{DirBuilderExt, FileTypeExt, MetadataExt},
        net::{UnixListener, UnixStream},
    },
    path::Path,
    time::Duration,
};

/// 每条连接只处理一次请求。换行已被 ZLE 替换为占位符，故可用作帧尾。
fn respond(mut stream: UnixStream, jieba: &Jieba) -> io::Result<()> {
    let timeout = Some(Duration::from_millis(100));
    stream.set_read_timeout(timeout)?;
    stream.set_write_timeout(timeout)?;
    let mut request = String::new();
    BufReader::new(&stream).read_line(&mut request)?;
    let Some(mask) = request.strip_suffix('\n') else {
        return Ok(());
    };

    let words = segment::words(jieba, mask);
    let mut reply = Vec::new();
    write!(reply, "{}:", mask.chars().count())?;
    for word in &words {
        write!(reply, "{} ", word.start)?;
    }
    reply.push(b':');
    for word in words {
        write!(reply, "{} ", word.end)?;
    }
    reply.push(b'\n');
    stream.write_all(&reply)
}

/// 同一用户的 shell 共用一份词典。先锁住目录再清理旧套接字，
/// 避免两个终端同时首次调用时互相移除正在监听的套接字。
pub fn serve(directory: &Path) -> io::Result<()> {
    DirBuilder::new()
        .recursive(true)
        .mode(0o700)
        .create(directory)?;
    let info = directory.symlink_metadata()?;
    if !info.is_dir() || info.mode() & 0o077 != 0 {
        return Err(io::Error::new(
            io::ErrorKind::PermissionDenied,
            "expected a private runtime directory",
        ));
    }
    let lock = File::open(directory)?;
    match lock.try_lock() {
        Ok(()) => {}
        Err(TryLockError::WouldBlock) => return Ok(()),
        Err(TryLockError::Error(error)) => return Err(error),
    }

    let socket = directory.join("v1.sock");
    if socket
        .symlink_metadata()
        .is_ok_and(|m| m.file_type().is_socket())
    {
        fs::remove_file(&socket)?;
    }
    let jieba = Jieba::new();
    let listener = UnixListener::bind(socket)?;
    for incoming in listener.incoming() {
        // 关闭终端、取消输入或半途断开的客户端不应影响其他 shell。
        let _ = respond(incoming?, &jieba);
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Read;
    use std::net::Shutdown;

    #[test]
    fn one_frame_per_connection_and_no_partial_results() -> io::Result<()> {
        let jieba = Jieba::new();
        for (request, expected) in [
            ("中文分词", ""),
            ("...\0中文分词\n第二行\n", "8:0 4 6 :3 6 8 \n"),
        ] {
            let (mut client, server) = UnixStream::pair()?;
            client.write_all(request.as_bytes())?;
            client.shutdown(Shutdown::Write)?;
            respond(server, &jieba)?;
            let mut reply = String::new();
            client.read_to_string(&mut reply)?;
            assert_eq!(reply, expected);
        }
        Ok(())
    }
}

mod segment;
mod server;

use std::{env, io, path::PathBuf};

fn main() -> io::Result<()> {
    let mut args = env::args_os().skip(1);
    match (args.next(), args.next(), args.next()) {
        (Some(command), Some(directory), None) if command == "serve" => {
            server::serve(&PathBuf::from(directory))
        }
        _ => Err(io::Error::new(
            io::ErrorKind::InvalidInput,
            "usage: zsh-segment serve <runtime-directory>",
        )),
    }
}

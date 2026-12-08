use std::io::Write;
use std::process::ExitCode;

fn main() -> ExitCode {
    let outcome = speced::run(std::env::args_os());
    // A closed pipe, as in `spc ready | head`, is not worth a panic.
    let _ = std::io::stdout().write_all(outcome.stdout.as_bytes());
    let _ = std::io::stderr().write_all(outcome.stderr.as_bytes());
    ExitCode::from(outcome.exit_code)
}

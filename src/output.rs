use serde_json::Value;

use crate::Error;

/// What a command found or did, in both forms that `spc` can print.
#[derive(Debug)]
pub struct Output {
    pub text: String,
    pub json: Value,
}

/// Everything one call prints, and its exit code.
#[derive(Debug, PartialEq)]
pub struct Outcome {
    pub stdout: String,
    pub stderr: String,
    pub exit_code: u8,
}

impl Outcome {
    /// Results go to stdout and errors go to stderr, in text and in JSON.
    pub fn new(result: Result<Output, Error>, json: bool) -> Self {
        match result {
            Ok(output) => Self {
                stdout: if json {
                    format!("{}\n", output.json)
                } else {
                    output.text
                },
                stderr: String::new(),
                exit_code: 0,
            },
            Err(error) => Self {
                stdout: String::new(),
                stderr: if json {
                    format!("{}\n", error.to_json())
                } else {
                    error.to_text()
                },
                exit_code: error.exit_code(),
            },
        }
    }

    pub(crate) fn help(text: String) -> Self {
        Self {
            stdout: text,
            stderr: String::new(),
            exit_code: 0,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn found() -> Result<Output, Error> {
        Ok(Output {
            text: "T1 write the parser\n".to_string(),
            json: json!({"tasks": ["T1"]}),
        })
    }

    #[test]
    fn a_result_goes_to_stdout_as_text() {
        let outcome = Outcome::new(found(), false);
        assert_eq!(outcome.stdout, "T1 write the parser\n");
        assert_eq!(outcome.stderr, "");
        assert_eq!(outcome.exit_code, 0);
    }

    #[test]
    fn a_result_goes_to_stdout_as_json() {
        let outcome = Outcome::new(found(), true);
        assert_eq!(outcome.stdout, "{\"tasks\":[\"T1\"]}\n");
        assert_eq!(outcome.stderr, "");
        assert_eq!(outcome.exit_code, 0);
    }
}

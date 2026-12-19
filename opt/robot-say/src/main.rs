use std::env;
use std::io::{self, ErrorKind, Write};
use std::process::ExitCode;

use unicode_width::{UnicodeWidthChar, UnicodeWidthStr};

/// The child from `robot-family.md`, with a longer left antenna that points
/// right. The empty first line only keeps the rows aligned here.
const ROBOT: &str = r"
    ╭───
    │   ╭──
  ╭─┬───┬─╮
  │ ●   ● │
  │   ─   │
  ╰───┬───╯
╭─────┴─────╮
│    144    │
╰──┬─────┬──╯
───╯     ╰───";

/// Column where the bubble starts, just right of the robot.
const BUBBLE_COLUMN: usize = 14;

/// Robot row with the mouth; the first line of text is level with it.
const MOUTH_ROW: usize = 4;

/// Widest line of text inside the bubble, in terminal cells.
const MAX_TEXT_WIDTH: usize = 40;

const USAGE: &str = "Usage: robot-say <text>...";

fn main() -> ExitCode {
    let args: Vec<String> = env::args_os()
        .skip(1)
        .map(|arg| arg.to_string_lossy().into_owned())
        .collect();

    if matches!(args.as_slice(), [flag] if flag == "-h" || flag == "--help") {
        return print(USAGE);
    }
    let text = args.join(" ");
    if text.trim().is_empty() {
        eprintln!("{USAGE}");
        return ExitCode::from(2);
    }
    print(&render(&text))
}

/// Prints to stdout; a closed pipe (as in `robot-say hi | head -1`) is fine.
fn print(output: &str) -> ExitCode {
    match writeln!(io::stdout(), "{output}") {
        Err(e) if e.kind() != ErrorKind::BrokenPipe => {
            eprintln!("robot-say: {e}");
            ExitCode::FAILURE
        }
        _ => ExitCode::SUCCESS,
    }
}

/// Draws the robot with a speech bubble to its right, coming from its mouth.
fn render(text: &str) -> String {
    let bubble = bubble(text);
    let robot: Vec<&str> = ROBOT.lines().skip(1).collect();
    let top = MOUTH_ROW - 1;
    (0..robot.len().max(top + bubble.len()))
        .map(|i| {
            let mut row = robot.get(i).copied().unwrap_or("").to_string();
            if let Some(right) = i.checked_sub(top).and_then(|j| bubble.get(j)) {
                let tail = if i == MOUTH_ROW { "──" } else { "" };
                let gap = BUBBLE_COLUMN - row.width() - tail.width();
                row += &" ".repeat(gap);
                row += tail;
                row += right;
            }
            row
        })
        .collect::<Vec<_>>()
        .join("\n")
}

fn bubble(text: &str) -> Vec<String> {
    let lines = wrap(text, MAX_TEXT_WIDTH);
    let inner = lines.iter().map(|l| l.width()).max().unwrap_or(0);
    let border = "─".repeat(inner + 2);

    let mut out = vec![format!("╭{border}╮")];
    for (i, line) in lines.iter().enumerate() {
        let edge = if i == 0 { '┤' } else { '│' };
        // Pad by hand: `{:<n}` counts chars, not terminal cells.
        let fill = " ".repeat(inner - line.width());
        out.push(format!("{edge} {line}{fill} │"));
    }
    out.push(format!("╰{border}╯"));
    out
}

/// Wraps at whitespace, keeps line breaks and splits words wider than `max`.
fn wrap(text: &str, max: usize) -> Vec<String> {
    let mut lines = Vec::new();
    for paragraph in text.trim().lines() {
        let mut line = String::new();
        for word in paragraph.split_whitespace() {
            // Drop control characters such as terminal escapes.
            let word: String = word.chars().filter(|c| !c.is_control()).collect();
            if !line.is_empty() && line.width() + 1 + word.width() > max {
                lines.push(std::mem::take(&mut line));
            }
            if !line.is_empty() {
                line.push(' ');
            }
            for c in word.chars() {
                if line.width() + c.width().unwrap_or(0) > max {
                    lines.push(std::mem::take(&mut line));
                }
                line.push(c);
            }
        }
        lines.push(line);
    }
    lines
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wraps_words_and_keeps_line_breaks() {
        assert_eq!(wrap("one two three\nfour", 7), ["one two", "three", "four"]);
    }

    #[test]
    fn splits_long_words() {
        assert_eq!(wrap("hi abcdefgh", 5), ["hi", "abcde", "fgh"]);
    }

    #[test]
    fn drops_control_characters() {
        assert_eq!(wrap("a\u{1b}b", 10), ["ab"]);
    }

    #[test]
    fn bubble_rows_have_equal_width() {
        for text in ["x", "hello", "héllo 日本\nok", &"long text ".repeat(20)] {
            let rows = bubble(text);
            assert!(
                rows.iter().all(|r| r.width() == rows[0].width()),
                "{rows:?}"
            );
        }
    }

    #[test]
    fn text_comes_from_the_mouth() {
        let out = render("hello");
        let row = out.lines().nth(MOUTH_ROW).unwrap();
        assert_eq!(row, "  │   ─   │ ──┤ hello │");
    }

    #[test]
    fn long_text_continues_below_the_robot() {
        let text = "line\n".repeat(20);
        let out = render(&text);
        assert_eq!(out.lines().count(), MOUTH_ROW + 21);
        assert!(out
            .lines()
            .skip(MOUTH_ROW)
            .all(|l| l.chars().count() > BUBBLE_COLUMN));
    }
}

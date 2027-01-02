//! Cards for a server, without pictures that would send files of this computer.
//!
//! EDS shows a picture that is stored in a card as a `file://` link to a copy in the book's own folder, and puts the
//! content of the file back in when it sends the card. It does that with any `file://` link of a `PHOTO` or `LOGO`,
//! also one that someone else wrote into a shared card. So only links to EDS's own copies are left in.

use std::path::Path;

use crate::photo::is_eds_copy;
use crate::vcard::unescape;

/// `card` without the pictures that link to a file that is not one of EDS's copies in `folder`, and how many were
/// left out. All other lines stay as they are written.
pub(crate) fn safe(card: &str, folder: &Path) -> (String, usize) {
    let (mut kept, mut left_out) = (String::with_capacity(card.len()), 0);
    let mut lines = physical_lines(card).into_iter().peekable();
    while let Some(first) = lines.next() {
        let mut raw = first.to_string();
        let mut line = without_break(first).to_string();
        while let Some(more) = lines.next_if(|l| l.starts_with([' ', '\t'])) {
            raw.push_str(more);
            line.push_str(&without_break(more)[1..]);
        }
        if sends_a_file(&line, folder) {
            left_out += 1;
        } else {
            kept.push_str(&raw);
        }
    }
    (kept, left_out)
}

/// The lines of `text` with their line breaks. EDS also ends a line at a lone CR.
fn physical_lines(text: &str) -> Vec<&str> {
    let bytes = text.as_bytes();
    let (mut out, mut start) = (Vec::new(), 0);
    for (i, b) in bytes.iter().enumerate() {
        let ends = *b == b'\n' || *b == b'\r' && bytes.get(i + 1) != Some(&b'\n');
        if ends {
            out.push(&text[start..=i]);
            start = i + 1;
        }
    }
    if start < text.len() {
        out.push(&text[start..]);
    }
    out
}

fn without_break(line: &str) -> &str {
    line.trim_end_matches(['\r', '\n'])
}

/// Whether EDS could read a file of this computer for the unfolded `line`. Wider than EDS's own reading of a line:
/// it does not matter here what is quoted, escaped or not a valid parameter.
fn sends_a_file(line: &str, folder: &Path) -> bool {
    let plain = line
        .chars()
        .filter(|c| !c.is_whitespace() && !c.is_control() && !matches!(c, '\\' | '"'))
        .collect::<String>()
        .to_ascii_lowercase();
    let Some(name_end) = plain.find([':', ';']) else {
        return false;
    };
    let (name, rest) = plain.split_at(name_end);
    // "item1.PHOTO" is a grouped property.
    if !matches!(name.rsplit('.').next(), Some("photo" | "logo")) {
        return false;
    }
    // Both can spell a link in other letters.
    let other_charset = rest
        .match_indices("charset=")
        .any(|(i, found)| !is_utf8(&rest[i + found.len()..]));
    if other_charset || rest.contains("quoted-printable") {
        return true;
    }
    match rest.matches(":file:").count() {
        0 => false,
        1 => !line
            .split_once(":file://")
            .is_some_and(|(_, path)| is_eds_copy(folder, &format!("file://{}", unescape(path)))),
        _ => true,
    }
}

fn is_utf8(charset: &str) -> bool {
    charset
        .strip_prefix("utf-8")
        .is_some_and(|after| after.starts_with([':', ';']))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_pictures_that_link_to_eds_own_copies_are_sent() {
        let folder = std::env::temp_dir().join(format!("eds-links-{}", std::process::id()));
        std::fs::create_dir_all(&folder).unwrap();
        for name in ["PHOTO-ab-5.PNG", "cache.db"] {
            std::fs::write(folder.join(name), "x").unwrap();
        }
        let link = folder.join("PHOTO-link-1");
        let _ = std::fs::remove_file(&link);
        std::os::unix::fs::symlink("/etc/hostname", &link).unwrap();
        let dir = folder.display();
        let left_out = |line: &str| {
            let card = format!("BEGIN:VCARD\r\n{line}\r\nTEL:1\r\nEND:VCARD\r\n");
            let (kept, n) = safe(&card, &folder);
            let without = "BEGIN:VCARD\r\nTEL:1\r\nEND:VCARD\r\n";
            assert_eq!(kept, if n == 0 { card.as_str() } else { without }, "{line}");
            n == 1
        };
        for line in [
            "PHOTO;VALUE=uri:file:///home/a/x",
            "item1.logo;value=\"URI\":file://localhost/home/a/x",
            "PHOTO:file:///home/a/x",
            "PHO\r\n TO;VALUE=uri:fi\r\n\tle:///home/a/x",
            "PHOTO;VALUE=uri;ENCODING=QUOTED-PRINTABLE:=66ile:///home/a/x",
            "PHOTO;VALUE=uri;CHARSET=UTF-7:+AGY-ile:///home/a/x",
            &format!("PHOTO;VALUE=uri:file://{dir}/cache.db"),
            &format!("PHOTO;VALUE=uri:file://{dir}/PHOTO-ab-5.PNG/../../x"),
            &format!("PHOTO;VALUE=uri:file://{dir}/PHOTO-link-1"),
            &format!("PHOTO;VALUE=uri;!\":file:///home/a/x;\":file://{dir}/PHOTO-ab-5.PNG"),
        ] {
            assert!(left_out(line), "sent: {line}");
        }
        for line in [
            &format!("PHOTO;VALUE=uri:file://{dir}/PHOTO-ab-5.PNG"),
            "PHOTO;VALUE=uri:https://example.test/a.png",
            "PHOTO;CHARSET=UTF-8;ENCODING=b;TYPE=PNG:iVBORw0K\r\n Ggo=",
            "NOTE:PHOTO;VALUE=uri:file:///home/a/x",
        ] {
            assert!(!left_out(line), "left out: {line}");
        }
        let _ = std::fs::remove_dir_all(&folder);
    }
}

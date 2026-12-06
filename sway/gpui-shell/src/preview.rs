use std::{
    io::{BufRead, Cursor, Read, Seek},
    path::PathBuf,
    process::Stdio,
    sync::Arc,
};

use anyhow::{Context, Result, ensure};
use gpui::{RenderImage, SharedString};
use image::{DynamicImage, Frame, ImageDecoder, ImageReader};
use smallvec::smallvec;

use crate::child_command;

pub enum Source {
    Wallpaper(PathBuf),
    Clipboard(u64),
}

pub enum Content {
    Image(Arc<RenderImage>),
    Text(SharedString),
}

impl Source {
    pub fn load(self) -> Result<Content> {
        match self {
            Self::Wallpaper(path) => image_preview(ImageReader::open(path)?.with_guessed_format()?),
            Self::Clipboard(id) => clipboard_preview(id),
        }
    }
}

fn clipboard_preview(id: u64) -> Result<Content> {
    const MAX_BYTES: u64 = 32 * 1024 * 1024;
    const MAX_TEXT_BYTES: usize = 64 * 1024;
    let mut child = child_command("cliphist")
        .args(["decode", &id.to_string()])
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()?;
    let mut bytes = Vec::new();
    let read = child
        .stdout
        .take()
        .context("missing clipboard capture pipe")?
        .take(MAX_BYTES + 1)
        .read_to_end(&mut bytes);
    if read.is_err() || bytes.len() as u64 > MAX_BYTES {
        let _ = child.kill();
    }
    let status = child.wait()?;
    read?;
    ensure!(
        bytes.len() as u64 <= MAX_BYTES,
        "Clipboard entry is too large to preview"
    );
    ensure!(status.success(), "Cannot read clipboard entry");

    if let Ok(format) = image::guess_format(&bytes) {
        return image_preview(ImageReader::with_format(Cursor::new(bytes), format));
    }
    let text = String::from_utf8(bytes)?;
    ensure!(
        !text.contains('\0') && !text.is_empty(),
        "Clipboard entry is not text"
    );
    let end = text.floor_char_boundary(text.len().min(MAX_TEXT_BYTES));
    let mut preview = text[..end].replace('\t', "    ");
    if end < text.len() {
        preview.push_str("\n\n… Preview truncated");
    }
    Ok(Content::Text(preview.into()))
}

fn image_preview(reader: ImageReader<impl BufRead + Seek>) -> Result<Content> {
    decode_reader(reader, 960, 600).map(Content::Image)
}

pub fn decode_render_image(
    bytes: &[u8],
    max_width: u32,
    max_height: u32,
) -> Result<Arc<RenderImage>> {
    let reader = ImageReader::new(Cursor::new(bytes)).with_guessed_format()?;
    decode_reader(reader, max_width, max_height)
}

fn decode_reader(
    reader: ImageReader<impl BufRead + Seek>,
    max_width: u32,
    max_height: u32,
) -> Result<Arc<RenderImage>> {
    let mut decoder = reader.into_decoder()?;
    ensure!(
        decoder.total_bytes() <= 256 * 1024 * 1024,
        "Image is too large to preview"
    );
    let orientation = decoder.orientation()?;
    let mut image = DynamicImage::from_decoder(decoder)?.thumbnail(max_width, max_height);
    image.apply_orientation(orientation);
    let mut pixels = image.into_rgba8();
    for pixel in pixels.as_chunks_mut::<4>().0 {
        pixel.swap(0, 2);
    }
    Ok(Arc::new(RenderImage::new(smallvec![Frame::new(pixels)])))
}

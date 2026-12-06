use std::{path::Path, sync::Arc};

use anyhow::{Result, ensure};
use gpui::RenderImage;
use image::{DynamicImage, Frame, ImageDecoder, ImageReader};
use smallvec::smallvec;

pub fn preview(path: &Path) -> Result<Arc<RenderImage>> {
    let mut decoder = ImageReader::open(path)?
        .with_guessed_format()?
        .into_decoder()?;
    ensure!(
        decoder.total_bytes() <= 256 * 1024 * 1024,
        "Wallpaper is too large to preview"
    );
    let orientation = decoder.orientation()?;
    let mut image = DynamicImage::from_decoder(decoder)?.thumbnail(960, 600);
    image.apply_orientation(orientation);
    let mut pixels = image.into_rgba8();
    for pixel in pixels.as_chunks_mut::<4>().0 {
        pixel.swap(0, 2);
    }
    Ok(Arc::new(RenderImage::new(smallvec![Frame::new(pixels)])))
}

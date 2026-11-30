export interface ImageViewport {
  offsetX: number
  offsetY: number
  left: number
  top: number
  width: number
  height: number
}

// Coordinates are fractions of the original image; letterboxing is outside this rectangle.
export function getImageViewport(viewWidth: number, viewHeight: number, aspect: number, scale: number,
  panX: number, panY: number): ImageViewport {
  if (viewWidth <= 0 || viewHeight <= 0 || aspect <= 0 || scale <= 0) {
    return { offsetX: 0, offsetY: 0, left: 0, top: 0, width: 1, height: 1 }
  }
  const drawnWidth = Math.min(viewWidth, viewHeight * aspect) * scale
  const drawnHeight = drawnWidth / aspect
  const limitX = Math.max(0, (drawnWidth - viewWidth) / 2)
  const limitY = Math.max(0, (drawnHeight - viewHeight) / 2)
  const offsetX = Math.max(-limitX, Math.min(limitX, panX))
  const offsetY = Math.max(-limitY, Math.min(limitY, panY))
  return {
    offsetX, offsetY,
    left: (limitX - offsetX) / drawnWidth,
    top: (limitY - offsetY) / drawnHeight,
    width: Math.min(1, viewWidth / drawnWidth),
    height: Math.min(1, viewHeight / drawnHeight)
  }
}

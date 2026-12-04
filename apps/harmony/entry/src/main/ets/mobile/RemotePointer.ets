import { LengthMetricsUnit } from '@kit.ArkUI';

// One painted shape of a pointer. With rim set, the stroke goes under the fill and shows only as an outer edge.
interface PointerLayer { d: string; fill: string; stroke: string; width: number; rim: boolean; }
// hotX and hotY mark the point that sits on the target. scale shrinks shapes that fill more of the box than the arrow.
interface PointerArt { hotX: number; hotY: number; scale: number; layers: PointerLayer[]; }
function layer(d: string, fill: string, stroke: string, width: number, rim: boolean): PointerLayer {
  return { d: d, fill: fill, stroke: stroke, width: width, rim: rim };
}
function line(d: string, color: string, width: number): PointerLayer { return layer(d, '', color, width, false); }

// Pointer name for a RemoteCursorShape reported by the host. One-way resize shapes share the two-way pointer.
export function remotePointerName(shape: number): string {
  switch (shape) {
    case 3: return 'cursor_hand';
    case 6: return 'cursor_cross';
    case 7: return 'cursor_text';
    case 8: return 'cursor_alias';
    case 9: return 'cursor_copy';
    case 10: return 'cursor_move';
    case 11: case 12: return 'cursor_blocked';
    case 13: return 'cursor_grab';
    case 14: return 'cursor_grabbing';
    case 15: case 18: case 20: case 25: return 'cursor_ew';
    case 16: case 17: case 19: case 26: return 'cursor_ns';
    case 21: case 24: case 27: return 'cursor_nesw';
    case 22: case 23: case 28: return 'cursor_nwse';
    default: return 'cursor';
  }
}
// Pointer artwork in a 24-unit box, drawn in the macOS style.
function pointerArt(name: string): PointerArt {
  switch (name) {
    case 'cursor_hand': return { hotX: 9.5, hotY: 3, scale: 0.8, layers: [line('M8 12.5V4.5a1.5 1.5 0 0 1 3 0V9.5a1.5 1.5 0 0 1 3 0v0.8a1.5 1.5 0 0 1 3 0v0.8a1.5 1.5 0 0 1 3 0V16a6 6 0 0 1 -6 6H11.8a6 6 0 0 1 -4.9 -2.6L3.6 14.2a1.6 1.6 0 0 1 2.5 -2L8 14.1Z', '#FFFFFF', 3), layer('M8 12.5V4.5a1.5 1.5 0 0 1 3 0V9.5a1.5 1.5 0 0 1 3 0v0.8a1.5 1.5 0 0 1 3 0v0.8a1.5 1.5 0 0 1 3 0V16a6 6 0 0 1 -6 6H11.8a6 6 0 0 1 -4.9 -2.6L3.6 14.2a1.6 1.6 0 0 1 2.5 -2L8 14.1Z', '#FFFFFF', '#000000', 1.2, false), line('M11 9.5V12.6M14 10.3V12.9M17 11.1V13.3', '#000000', 1.1)] };
    case 'cursor_grab': return { hotX: 12, hotY: 12, scale: 0.8, layers: [line('M7.5 12.5V6.5a1.4 1.4 0 0 1 2.8 0V5a1.4 1.4 0 0 1 2.8 0V6a1.4 1.4 0 0 1 2.8 0V8a1.4 1.4 0 0 1 2.8 0V15.5a6 6 0 0 1 -6 6H11.5a6 6 0 0 1 -4.9 -2.6L3.4 13.9a1.5 1.5 0 0 1 2.4 -1.8L7.5 13.9Z', '#FFFFFF', 3), layer('M7.5 12.5V6.5a1.4 1.4 0 0 1 2.8 0V5a1.4 1.4 0 0 1 2.8 0V6a1.4 1.4 0 0 1 2.8 0V8a1.4 1.4 0 0 1 2.8 0V15.5a6 6 0 0 1 -6 6H11.5a6 6 0 0 1 -4.9 -2.6L3.4 13.9a1.5 1.5 0 0 1 2.4 -1.8L7.5 13.9Z', '#FFFFFF', '#000000', 1.2, false), line('M10.3 6.5V11.6M13.1 6V11.6M15.9 8V11.6', '#000000', 1.1)] };
    case 'cursor_grabbing': return { hotX: 12, hotY: 12, scale: 0.8, layers: [line('M7.5 13V9.8a1.4 1.4 0 0 1 2.8 0V9a1.4 1.4 0 0 1 2.8 0V9.4a1.4 1.4 0 0 1 2.8 0V10.2a1.4 1.4 0 0 1 2.8 0V15.5a6 6 0 0 1 -6 6H11.5a6 6 0 0 1 -4.9 -2.6L5 16.2a1.6 1.6 0 0 1 1.4 -2.8L7.5 14.3Z', '#FFFFFF', 3), layer('M7.5 13V9.8a1.4 1.4 0 0 1 2.8 0V9a1.4 1.4 0 0 1 2.8 0V9.4a1.4 1.4 0 0 1 2.8 0V10.2a1.4 1.4 0 0 1 2.8 0V15.5a6 6 0 0 1 -6 6H11.5a6 6 0 0 1 -4.9 -2.6L5 16.2a1.6 1.6 0 0 1 1.4 -2.8L7.5 14.3Z', '#FFFFFF', '#000000', 1.2, false), line('M10.3 9.8V12.4M13.1 9.4V12.4M15.9 10.2V12.4', '#000000', 1.1)] };
    case 'cursor_copy': return { hotX: 4, hotY: 2.5, scale: 1, layers: [layer('M4 2.5L4 15.37L7.04 12.56L9.15 17.48L11.18 16.62L9.15 11.78L13.2 11.78Z', '#000000', '#FFFFFF', 2.2, true), layer('M12.6 17.6a4.4 4.4 0 1 0 8.8 0a4.4 4.4 0 1 0 -8.8 0', '#34C759', '#FFFFFF', 2.2, true), line('M17 15.1v5M14.5 17.6h5', '#FFFFFF', 1.5)] };
    case 'cursor_blocked': return { hotX: 4, hotY: 2.5, scale: 1, layers: [layer('M4 2.5L4 15.37L7.04 12.56L9.15 17.48L11.18 16.62L9.15 11.78L13.2 11.78Z', '#000000', '#FFFFFF', 2.2, true), layer('M12.6 17.6a4.4 4.4 0 1 0 8.8 0a4.4 4.4 0 1 0 -8.8 0', '#FFFFFF', '#FFFFFF', 2.2, true), line('M13.7 17.6a3.3 3.3 0 1 0 6.6 0a3.3 3.3 0 1 0 -6.6 0M14.7 15.3l4.6 4.6', '#FF3B30', 1.4)] };
    case 'cursor_alias': return { hotX: 4, hotY: 2.5, scale: 1, layers: [layer('M4 2.5L4 15.37L7.04 12.56L9.15 17.48L11.18 16.62L9.15 11.78L13.2 11.78Z', '#000000', '#FFFFFF', 2.2, true), layer('M12.6 17.6a4.4 4.4 0 1 0 8.8 0a4.4 4.4 0 1 0 -8.8 0', '#FFFFFF', '#FFFFFF', 2.2, true), line('M13.7 17.6a3.3 3.3 0 1 0 6.6 0a3.3 3.3 0 1 0 -6.6 0', '#000000', 1), line('M15.4 19.2l3.2-3.2M16 15.9h2.7v2.7', '#000000', 1.3)] };
    case 'cursor_text': return { hotX: 12, hotY: 12, scale: 1, layers: [line('M8.8 3.5c1.8 0 3.2 0.6 3.2 2c0 -1.4 1.4 -2 3.2 -2M12 5.5v13M8.8 20.5c1.8 0 3.2 -0.6 3.2 -2c0 1.4 1.4 2 3.2 2M10.6 13.5h2.8', '#FFFFFF', 3.6), line('M8.8 3.5c1.8 0 3.2 0.6 3.2 2c0 -1.4 1.4 -2 3.2 -2M12 5.5v13M8.8 20.5c1.8 0 3.2 -0.6 3.2 -2c0 1.4 1.4 2 3.2 2M10.6 13.5h2.8', '#000000', 1.4)] };
    case 'cursor_cross': return { hotX: 12, hotY: 12, scale: 1, layers: [line('M12 3.5v17M3.5 12h17', '#FFFFFF', 3.6), line('M12 3.5v17M3.5 12h17', '#000000', 1.4)] };
    case 'cursor_ew': return { hotX: 12, hotY: 12, scale: 1, layers: [layer('M3.36 12.88Q2.4 12 3.36 11.12L6.72 8.01Q7.6 7.2 7.6 8.4L7.6 9.8Q7.6 10.3 8.1 10.3L15.9 10.3Q16.4 10.3 16.4 9.8L16.4 8.4Q16.4 7.2 17.28 8.01L20.64 11.12Q21.6 12 20.64 12.88L17.28 15.99Q16.4 16.8 16.4 15.6L16.4 14.2Q16.4 13.7 15.9 13.7L8.1 13.7Q7.6 13.7 7.6 14.2L7.6 15.6Q7.6 16.8 6.72 15.99Z', '#000000', '#FFFFFF', 2.4, true)] };
    case 'cursor_ns': return { hotX: 12, hotY: 12, scale: 1, layers: [layer('M11.12 3.36Q12 2.4 12.88 3.36L15.99 6.72Q16.8 7.6 15.6 7.6L14.2 7.6Q13.7 7.6 13.7 8.1L13.7 15.9Q13.7 16.4 14.2 16.4L15.6 16.4Q16.8 16.4 15.99 17.28L12.88 20.64Q12 21.6 11.12 20.64L8.01 17.28Q7.2 16.4 8.4 16.4L9.8 16.4Q10.3 16.4 10.3 15.9L10.3 8.1Q10.3 7.6 9.8 7.6L8.4 7.6Q7.2 7.6 8.01 6.72Z', '#000000', '#FFFFFF', 2.4, true)] };
    case 'cursor_nesw': return { hotX: 12, hotY: 12, scale: 1, layers: [layer('M7.22 18.02Q5.92 18.08 5.98 16.78L6.15 12.77Q6.2 11.58 7.05 12.42L7.83 13.2Q8.18 13.56 8.54 13.2L13.2 8.54Q13.56 8.18 13.2 7.83L12.42 7.05Q11.58 6.2 12.77 6.15L16.78 5.98Q18.08 5.92 18.02 7.22L17.85 11.23Q17.8 12.42 16.95 11.58L16.17 10.8Q15.82 10.44 15.46 10.8L10.8 15.46Q10.44 15.82 10.8 16.17L11.58 16.95Q12.42 17.8 11.23 17.85Z', '#000000', '#FFFFFF', 2.4, true)] };
    case 'cursor_nwse': return { hotX: 12, hotY: 12, scale: 1, layers: [layer('M5.98 7.22Q5.92 5.92 7.22 5.98L11.23 6.15Q12.42 6.2 11.58 7.05L10.8 7.83Q10.44 8.18 10.8 8.54L15.46 13.2Q15.82 13.56 16.17 13.2L16.95 12.42Q17.8 11.58 17.85 12.77L18.02 16.78Q18.08 18.08 16.78 18.02L12.77 17.85Q11.58 17.8 12.42 16.95L13.2 16.17Q13.56 15.82 13.2 15.46L8.54 10.8Q8.18 10.44 7.83 10.8L7.05 11.58Q6.2 12.42 6.15 11.23Z', '#000000', '#FFFFFF', 2.4, true)] };
    case 'cursor_move': return { hotX: 12, hotY: 12, scale: 1, layers: [layer('M11.27 3.22Q12 2.4 12.73 3.22L14.73 5.45Q15.4 6.2 14.45 6.2L13.9 6.2Q13.5 6.2 13.5 6.6L13.5 10.1Q13.5 10.5 13.9 10.5L17.4 10.5Q17.8 10.5 17.8 10.1L17.8 9.55Q17.8 8.6 18.55 9.27L20.78 11.27Q21.6 12 20.78 12.73L18.55 14.73Q17.8 15.4 17.8 14.45L17.8 13.9Q17.8 13.5 17.4 13.5L13.9 13.5Q13.5 13.5 13.5 13.9L13.5 17.4Q13.5 17.8 13.9 17.8L14.45 17.8Q15.4 17.8 14.73 18.55L12.73 20.78Q12 21.6 11.27 20.78L9.27 18.55Q8.6 17.8 9.55 17.8L10.1 17.8Q10.5 17.8 10.5 17.4L10.5 13.9Q10.5 13.5 10.1 13.5L6.6 13.5Q6.2 13.5 6.2 13.9L6.2 14.45Q6.2 15.4 5.45 14.73L3.22 12.73Q2.4 12 3.22 11.27L5.45 9.27Q6.2 8.6 6.2 9.55L6.2 10.1Q6.2 10.5 6.6 10.5L10.1 10.5Q10.5 10.5 10.5 10.1L10.5 6.6Q10.5 6.2 10.1 6.2L9.55 6.2Q8.6 6.2 9.27 5.45Z', '#000000', '#FFFFFF', 2.4, true)] };
    default: return { hotX: 4, hotY: 2.5, scale: 1, layers: [layer('M4 2.5L4 19L7.9 15.4L10.6 21.7L13.2 20.6L10.6 14.4L15.8 14.4Z', '#000000', '#FFFFFF', 2.6, true)] };
  }
}
// Offset in vp from the top-left corner of a pointer drawn at the given size to its hotspot.
export function remotePointerHotspot(name: string, extent: number): number[] {
  const art = pointerArt(name), unit = art.scale * extent / 24;
  return [art.hotX * unit, art.hotY * unit];
}
@Component
export struct RemotePointer {
  @Prop @Watch('draw') name: string = 'cursor';
  extent: number = 24;
  private context: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true), LengthMetricsUnit.PX);
  private draw(): void {
    const ctx = this.context, size = this.getUIContext().vp2px(this.extent), art = pointerArt(this.name), unit = art.scale * size / 24;
    ctx.clearRect(0, 0, size, size); ctx.save(); ctx.scale(unit, unit); ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    art.layers.forEach((item: PointerLayer) => {
      const path = new Path2D(item.d, LengthMetricsUnit.PX);
      ctx.strokeStyle = item.stroke; ctx.lineWidth = item.width;
      if (item.rim) ctx.stroke(path);
      if (item.fill) { ctx.fillStyle = item.fill; ctx.fill(path); }
      if (!item.rim) ctx.stroke(path);
    });
    ctx.restore();
  }
  build() {
    Canvas(this.context).width(this.extent).height(this.extent).onReady(() => this.draw())
      .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }
}

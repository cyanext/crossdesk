import { accessibility } from '@kit.AccessibilityKit';
import { RemoteShortcut, RemoteShortcuts } from './RemoteShortcuts';
import { RemoteShortcutPanel, RemoteShortcutManager } from './RemoteShortcutPanel';
import { tr } from './Localization';
import { ResolutionMode, resolutionLabel } from './RemoteDisplayResolutions';
import { MobileController, MobileState } from './MobileController';
import { RemoteViewport, MouseInput, TouchInput, GripDrag, NativeTouchInput, TouchPoint, clamp, NetworkStatistics, Traffic, asciiKey, videoFrameRates } from './ControllerModels';
import { MobileTheme, MobileSegment, MobileIcon, MobileIconButton } from './MobileWidgets';
import { RemotePointer, remotePointerName, remotePointerHotspot } from './RemotePointer';
import { MobileGamePad } from './MobileGamePad';
import { RemoteSystemKeyboard } from './RemoteSystemKeyboard';
import { window } from '@kit.ArkUI';
import { vibrator } from '@kit.SensorServiceKit';

interface KeyRow { keys: string[]; }
interface WarningObstacle { x: number; y: number; width: number; height: number; }
// 鼠标键做成几个独立的圆形浮钮，位置固定，不跟着指针走
const mouseButtonSize: number = 46;
const wheelWidth: number = 30;
const wheelHeight: number = 116;
const toolbarHeight: number = 46;
// 浮层统一用半透明，尽量少挡画面
const panelIdle: string = '#8C1C1C1E';
// 鼠标键和滚轮的图标：白色主体加一圈蓝灰细边，按下的那个键和滑块上的防滑纹用应用图标上的深蓝
const glyphBody: string = '#FFFFFF';
const glyphLine: string = '#8DA6C8';
const glyphKey: string = '#B3255397';
// 滚轮滑块的高度
const wheelThumb: number = 30;
const panelHeld: string = '#E6255397';
const systemBarHeight: number = 48;
@Component
export struct MobileRemoteView {
  @ObjectLink @Watch('stateChanged') state: MobileState;
  controller?: MobileController;
  @State private viewWidth: number = 1;
  @State private viewHeight: number = 1;
  @State private videoWidth: number = 1;
  @State private videoHeight: number = 1;
  @State private videoLeft: number = 0;
  @State private videoTop: number = 0;
  @State private zoom: number = 1;
  @State private cursorX: number = 0;
  @State private cursorY: number = 0;
  @State private menu: string = '';
  @State private menuHeight: number = 390;
  @State private warningHeight: number = 48;
  @State private viewGlobal: TouchPoint = { x: 0, y: 0 };
  private announcedWarning: string = '';
  @State private endpointsExpanded: boolean = false;
  @State private keyboardHeight: number = 220;
  @State private keyboard: boolean = false;
  @State private computerKeyboard: boolean = false;
  // 系统键盘模式：调起手机自带输入法，选好的字整段发给被控端，可以直接打中文
  @State private systemKeyboard: boolean = true;
  @State private imeHeight: number = 0;
  @State private windowHeight: number = 0;
  @State private rootHeight: number = 0;
  private rootGlobalY: number = 0;
  private imeTimer: number = -1;
  private imeShown: boolean = false;
  private imeWindow?: window.Window;
  private imeListener: (height: number) => void = (height: number): void => this.imeChanged(height);
  private system: RemoteSystemKeyboard = new RemoteSystemKeyboard({
    text: (text: string) => this.controller?.inputText(text),
    key: (code: number) => this.controller?.chord(code, []),
    hidden: () => { if (this.keyboard && this.systemKeyboard) this.closeKeyboard(); }
  });
  @State private shortcutPanel: boolean = false;
  @State private shortcutManager: boolean = false;
  @State private pinnedShortcuts: RemoteShortcut[] = [];
  @State private shortcutRevision: number = 0;
  private shortcutStore?: RemoteShortcuts;
  private shortcutPlatform: string = '';
  @State private shift: boolean = false;
  @State private modifiers: number[] = [];
  @State private keyboardX: number = 8;
  @State private keyboardY: number = 150;
  @State private gameActive: boolean = false;
  @State private gameReset: number = 0;
  @State private mouseVisible: boolean = true;
  @State private physicalCursor: boolean = false;
  @State private leftHeld: boolean = false;
  // Long press armed, and touch drag in progress. Both change the pointer icon.
  @State private armed: boolean = false;
  @State private dragging: boolean = false;
  // How far each control group was dragged from its default place: the left and right buttons, and the wheel.
  @State private pairShiftX: number = 0;
  @State private pairShiftY: number = 0;
  @State private wheelShiftX: number = 0;
  @State private wheelShiftY: number = 0;
  // The group being moved: 0 the button pair, 1 the wheel group, -1 none.
  @State private movingGroup: number = -1;
  private grip: GripDrag = new GripDrag();
  private gripTimer: number = -1;
  // Buttons that are touched but whose press has not been sent to the host yet.
  private pendingButtons: Set<number> = new Set();
  // Fingers currently on the remote picture.
  private viewTouchIds: Set<number> = new Set();
  @State private rightHeld: boolean = false;
  @State private wheelHeld: boolean = false;
  @State private wheelOffset: number = 0;
  private wheelTimer: number = -1;
  private surface: XComponentController = new XComponentController();
  private viewport: RemoteViewport = new RemoteViewport();
  private mouse: MouseInput = new MouseInput((x: number, y: number, flag: number, scroll: number) => {
    this.controller?.pointer(x, y, flag, scroll); this.updateCursor();
  });
  private touches: TouchInput = new TouchInput(this.viewport, this.mouse);
  @State private nativeTouch: boolean = false;
  private nativeInput: NativeTouchInput = new NativeTouchInput();
  private longTimer: number = -1;
  private lastReset: number = -1;
  private lastWidth: number = 0;
  private lastHeight: number = 0;
  private lastRelative: boolean = true;
  private barTouches: Map<number, TouchObject> = new Map();
  // 虚拟鼠标键按下的时间。按住不满 300ms 时手指的移动不带动指针，避免点按时的抖动变成拖拽
  private barDownAt: Map<number, number> = new Map();
  private wheelY: number = 0;
  private keyboardOriginX: number = 0;
  private keyboardOriginY: number = 0;
  aboutToAppear(): void {
    if (this.controller) {
      this.controller.releaseInput = () => this.release(); this.shortcutStore = new RemoteShortcuts(this.controller.store);
      const store = this.controller.store;
      this.pairShiftX = store.number('mousePairShiftX', 0); this.pairShiftY = store.number('mousePairShiftY', 0);
      this.wheelShiftX = store.number('mouseWheelShiftX', 0); this.wheelShiftY = store.number('mouseWheelShiftY', 0);
    }
    this.refreshShortcuts(); this.stateChanged();
    this.touches.feedback = (kind: string) => { this.haptic(kind === 'drag'); this.syncGesture(); };
    this.imeWindow = this.controller?.platform.mainWindow();
    try { this.imeWindow?.on('keyboardHeightChange', this.imeListener); } catch { /* Bar stays at the bottom. */ }
  }
  private imeChanged(height: number): void {
    const ui = this.getUIContext();
    try { this.windowHeight = ui.px2vp(this.imeWindow?.getWindowProperties().windowRect.height ?? 0); } catch { this.windowHeight = 0; }
    this.imeHeight = ui.px2vp(height);
    if (height > 0) { this.imeShown = true; if (this.imeTimer >= 0) { clearTimeout(this.imeTimer); this.imeTimer = -1; } }
    else if (this.imeShown) {
      // The user hid the IME with its own button, the back gesture or by leaving the app.
      this.imeShown = false;
      if (this.keyboard && this.systemKeyboard) this.closeKeyboard();
    }
    this.fit();
  }
  // 输入法盖住本页底部多少。页面本身被系统缩过时这里就是 0
  private imeOverlap(): number {
    if (!this.keyboard || !this.systemKeyboard || this.imeHeight <= 0 || this.windowHeight <= 0 || this.rootHeight <= 0) return 0;
    const covered = this.rootGlobalY + this.rootHeight - (this.windowHeight - this.imeHeight);
    return clamp(covered, 0, Math.max(0, this.rootHeight - systemBarHeight - 120));
  }
  private barHeight(): number { return this.keyboard && this.systemKeyboard ? systemBarHeight : toolbarHeight; }
  // 输入法弹出时画面收到上半屏，不被键盘盖住
  private videoAreaHeight(): number {
    return Math.max(1, this.rootHeight - this.barHeight() - this.imeOverlap());
  }
  private openKeyboard(system: boolean): void {
    this.menu = ''; this.modifiers = []; this.shift = false;
    const floating = this.keyboard && !this.systemKeyboard;
    this.systemKeyboard = system;
    if (!system) {
      this.system.close();
      if (!floating) {
        this.keyboardX = (this.viewWidth - this.keyboardWidth()) / 2; this.keyboardY = Math.max(8, this.viewHeight - this.keyboardHeight - 20);
      }
      this.keyboard = true; return;
    }
    this.shortcutPanel = false; this.computerKeyboard = false;
    this.keyboard = true; this.imeShown = false;
    this.system.open().then((failure: string) => {
      if (!this.keyboard || !this.systemKeyboard || failure === 'cancelled') return;
      if (failure) { this.controller?.toast(`${tr("无法调出系统键盘")}（${failure}）`); this.openKeyboard(false); return; }
      // Attaching does not always raise the keyboard, for example right after the app regains focus.
      if (this.imeTimer >= 0) clearTimeout(this.imeTimer);
      this.imeTimer = setTimeout(() => {
        this.imeTimer = -1;
        if (this.keyboard && this.systemKeyboard && this.imeHeight <= 0) this.system.show();
      }, 700);
    });
  }
  private closeKeyboard(): void {
    if (this.imeTimer >= 0) { clearTimeout(this.imeTimer); this.imeTimer = -1; }
    this.system.close();
    this.keyboard = false; this.modifiers = []; this.shift = false; this.imeShown = false; this.imeHeight = 0;
    this.viewport.setKeyboardBounds(); this.fit();
  }
  private keyboardRect(): WarningObstacle {
    const kb = this.keyboardPosition();
    return { x: kb.x, y: kb.y, width: this.keyboardWidth(), height: this.keyboardHeight };
  }
  private refreshShortcuts(): void { this.pinnedShortcuts = this.shortcutStore?.pinned(this.state.platform) ?? []; this.shortcutRevision++; }
  private sendShortcut(item: RemoteShortcut): void {
    if (!this.state.ready || item.platform !== RemoteShortcuts.platform(this.state.platform)) return;
    this.modifiers = []; this.shift = false;
    if (item.service) this.controller?.sas(); else this.controller?.chord(item.key, item.modifiers);
  }
  private manageShortcuts(): void { this.controller?.release(); this.menu = ''; this.shortcutManager = true; }
  aboutToDisappear(): void {
    this.stopWheel(); this.endGrip();
    this.system.close();
    try { this.imeWindow?.off('keyboardHeightChange', this.imeListener); } catch { /* Window already gone. */ }
    this.release(); if (this.controller) this.controller.releaseInput = () => {}; this.controller?.surface('0');
  }
  private stateChanged(): void {
    const warning = this.state.ready ? this.state.privacyWarning : '';
    if (warning !== this.announcedWarning) {
      this.announcedWarning = warning;
      const context = this.getUIContext().getHostContext();
      if (warning && context && accessibility.isOpenAccessibilitySync()) {
        accessibility.sendAccessibilityEvent({ type: 'announceForAccessibilityNotInterrupt',
          bundleName: context.applicationInfo.name, triggerAction: 'common',
          textAnnouncedForAccessibility: warning }).catch(() => {});
      }
    }
    if (!this.state.supportsNativeTouch) this.nativeTouch = false;
    if (!this.state.ready) this.gameActive = false;
    // A dialog's own text field takes over the IME, so leave system keyboard mode first.
    if (this.keyboard && this.systemKeyboard && (!this.state.ready || this.state.modal)) this.closeKeyboard();
    if (!this.state.ready || this.state.modal === 'privacyUnlock') this.shortcutManager = false;
    if (this.shortcutPlatform !== this.state.platform) {
      this.shortcutPlatform = this.state.platform; this.shortcutManager = false; this.refreshShortcuts();
    }
    if (this.lastReset !== this.state.viewportReset || this.lastRelative !== this.state.relative) {
      this.release();
      if (this.lastReset !== this.state.viewportReset) { this.viewport.reset(); this.applyViewport(); }
      this.lastReset = this.state.viewportReset; this.lastRelative = this.state.relative;
    }
    this.touches.relative = this.state.relative;
    if (this.lastWidth !== this.state.width || this.lastHeight !== this.state.height) {
      this.lastWidth = this.state.width; this.lastHeight = this.state.height; this.fit();
    } else { this.applyViewport(); }
  }
  private release(): void {
    if (this.nativeInput.reset()) this.controller?.touchFrame([]);
    if (this.gameActive) this.gameReset++;
    this.touches.cancel(); this.barTouches.clear(); this.leftHeld = this.rightHeld = this.wheelHeld = false; this.modifiers = []; this.armed = this.dragging = false;
    this.pendingButtons.clear(); this.viewTouchIds.clear(); this.endGrip();
    if (this.longTimer >= 0) clearTimeout(this.longTimer); this.longTimer = -1;
  }
  private fit(): void { this.viewport.fit(this.viewWidth, this.viewHeight, this.state.width, this.state.height); this.applyViewport(); }
  private applyViewport(): void {
    if (this.mouse.virtualPointer) { this.mouse.virtualPointer = undefined; this.viewport.constrain(); }
    this.videoWidth = this.viewport.baseWidth; this.videoHeight = this.viewport.baseHeight; this.zoom = this.viewport.scale;
    this.videoLeft = this.viewport.baseLeft + this.viewport.offsetX; this.videoTop = this.viewport.baseTop + this.viewport.offsetY; this.updateCursor();
  }
  private updateCursor(): void {
    this.cursorX = this.viewport.left() + this.mouse.x * this.viewport.width(); this.cursorY = this.viewport.top() + this.mouse.y * this.viewport.height();
  }
  private syncGesture(): void { this.armed = this.touches.armed(); this.dragging = this.mouse.gesture; }
  // A short tick when a long press arms, a firmer one when the drag starts.
  private haptic(strong: boolean): void {
    try {
      vibrator.startVibration({ type: 'preset', effectId: strong ? 'haptic.effect.hard' : 'haptic.effect.sharp', count: 1 }, { usage: 'touch' })
        .catch(() => { vibrator.startVibration({ type: 'time', duration: strong ? 30 : 15 }, { usage: 'touch' }).catch(() => {}); });
    } catch { /* No vibrator on this device. */ }
  }
  // The remote shape wins unless it is the plain arrow, so a resize drag keeps its arrows.
  private pointerIcon(): string {
    const icon = remotePointerName(this.state.cursorShape);
    if (icon !== 'cursor' && icon !== 'cursor_grab') return icon;
    return this.dragging || this.leftHeld ? 'cursor_grabbing' : this.armed ? 'cursor_grab' : icon;
  }
  private touch(event: TouchEvent): void {
    if (event.source === SourceType.Mouse) return;
    if (this.nativeTouch && this.state.supportsNativeTouch) {
      if (event.type === TouchType.Cancel) { this.release(); return; }
      const phase = event.type === TouchType.Down ? 0 : event.type === TouchType.Up ? 2 : 1;
      const points = this.nativeInput.frame(event.changedTouches, phase, this.viewport);
      if (points.length > 0) this.controller?.touchFrame(points);
      return;
    }
    const kind = event.type === TouchType.Down ? 'down' : event.type === TouchType.Move ? 'move' : event.type === TouchType.Up ? 'up' : 'cancel';
    if (kind === 'cancel') this.viewTouchIds.clear();
    else if (kind !== 'move') event.changedTouches.forEach((t: TouchObject) => { if (kind === 'down') this.viewTouchIds.add(t.id); else this.viewTouchIds.delete(t.id); });
    // A finger on the picture turns a waiting button into a held one, before the pointer moves.
    if (kind === 'down') this.commitButtons();
    if (kind === 'down') {
      this.touches.begin(); if (this.longTimer >= 0) clearTimeout(this.longTimer);
      if (event.touches.length === 1) this.longTimer = setTimeout(() => this.touches.hold(), 500);
    }
    if (kind === 'up' || kind === 'cancel' || event.touches.length > 1) { if (this.longTimer >= 0) clearTimeout(this.longTimer); this.longTimer = -1; }
    this.physicalCursor = false;
    this.touches.touch(event.touches.map((t: TouchObject): TouchPoint => ({ x: t.x, y: t.y })), kind); this.applyViewport(); this.syncGesture();
  }
  private physicalMouse(event: MouseEvent): void {
    this.physicalCursor = true;
    if (!this.viewport.contains(event.x, event.y) && event.action !== MouseAction.Release) return;
    if (event.action === MouseAction.Move && this.keyboard) {
      this.viewport.panForAbsolutePointer(event.x, event.y);
      this.applyViewport();
    }
    this.mouse.move(this.viewport.x(event.x), this.viewport.y(event.y));
    const button = event.button === MouseButton.Left ? 0 : event.button === MouseButton.Right ? 1 : event.button === MouseButton.Middle ? 2 : -1;
    if (button >= 0 && (event.action === MouseAction.Press || event.action === MouseAction.Release))
      this.mouse.physicalButton(button, event.action === MouseAction.Press);
  }
  // 鼠标键：0 左键、2 右键。按住某个键时，另一根手指在画面上滑动就是拖拽。
  // 单独按下时先不把按下发给主机：很快松开是点击，另一根手指落到画面上才算按住，
  // 单独按住满 1 秒则震动并进入挪位置，这组按键跟着手指走，松手后不点击。
  private buttonTouch(event: TouchEvent, button: number): void {
    const previous = this.barTouches.get(button);
    const p = previous ? event.changedTouches.find((t: TouchObject) => t.id === previous.id) : event.changedTouches[0];
    if (event.type === TouchType.Down && !previous && p) {
      this.barTouches.set(button, p); this.physicalCursor = false; this.haptic(false);
      if (this.viewTouchIds.size > 0 || this.barTouches.size > 1) { this.commitButtons(); this.pressButton(button, true); }
      else { this.pendingButtons.add(button); this.startGrip(p, 0); }
    } else if (previous && p && event.type === TouchType.Move) {
      if (this.pendingButtons.has(button)) this.moveGrip(p);
    } else if (previous && (event.type === TouchType.Cancel || (event.type === TouchType.Up && p))) {
      this.barTouches.delete(button);
      if (!this.pendingButtons.delete(button)) this.pressButton(button, false);
      else if (!this.endGrip() && event.type === TouchType.Up) this.clickButton(button);
    }
    this.syncButtons();
  }
  private syncButtons(): void {
    this.leftHeld = this.barTouches.has(0) || this.mouse.left; this.rightHeld = this.barTouches.has(2) || this.mouse.right;
  }
  // Sends the presses that were held back. Called when the hold turns out to be a held button.
  private commitButtons(): void {
    if (this.pendingButtons.size === 0) return;
    this.endGrip();
    this.pendingButtons.forEach((button: number) => this.pressButton(button, true)); this.pendingButtons.clear(); this.syncButtons();
  }
  private clickButton(button: number): void { this.mouse.click(button === 2); }
  // The hold that can move a control group: 0 the left and right buttons, 1 the wheel.
  private startGrip(p: TouchObject, group: number): void {
    this.grip.begin(p.windowX, p.windowY, group === 0 ? this.pairShiftX : this.wheelShiftX, group === 0 ? this.pairShiftY : this.wheelShiftY);
    if (this.gripTimer >= 0) clearTimeout(this.gripTimer);
    this.gripTimer = setTimeout(() => { this.gripTimer = -1; if (this.grip.arm()) { this.movingGroup = group; this.haptic(true); } }, GripDrag.HOLD_MS);
  }
  private moveGrip(p: TouchObject): void {
    const shift = this.grip.move(p.windowX, p.windowY);
    if (!shift) return;
    if (this.movingGroup === 0) { this.pairShiftX = shift.x; this.pairShiftY = shift.y; } else { this.wheelShiftX = shift.x; this.wheelShiftY = shift.y; }
  }
  // True when the hold had armed, so the group was being moved and its place is now saved.
  private endGrip(): boolean {
    if (this.gripTimer >= 0) { clearTimeout(this.gripTimer); this.gripTimer = -1; }
    this.movingGroup = -1;
    if (!this.grip.end()) return false;
    this.saveControlPlaces(); return true;
  }
  private pressButton(button: number, down: boolean): void {
    this.mouse.button(button === 0, down);
  }
  // 滚轮条：点滑块上方或下方滚一格，按住连续滚；拖滑块，离中间越远滚得越快。
  // 按住滑块不动满 1 秒则震动并进入挪位置，滚轮条跟着手指走。
  private wheelTouch(event: TouchEvent, part: number): void {
    const p = event.changedTouches[0];
    if (event.type === TouchType.Down && p) {
      this.commitButtons(); this.stopWheel(); this.physicalCursor = false; this.wheelY = p.screenY; this.wheelHeld = true;
      if (part !== 0) { this.haptic(false); this.mouse.scroll(part); this.wheelTimer = setTimeout(() => this.repeatWheel(part, 70), 380); }
      else { this.wheelTimer = setTimeout(() => this.repeatWheel(0, 0), 60); this.startGrip(p, 1); }
    } else if (event.type === TouchType.Move && p && part === 0) {
      if (this.movingGroup === 1) { this.wheelOffset = 0; this.moveGrip(p); return; }
      const limit = (wheelHeight - wheelThumb) / 2 - 2;
      this.wheelOffset = clamp(p.screenY - this.wheelY, -limit, limit);
      // Once the thumb is dragged it is a scroll, not a hold.
      if (Math.abs(this.wheelOffset) > 6) this.endGrip();
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.stopWheel(); this.endGrip();
    }
  }
  private repeatWheel(part: number, interval: number): void {
    if (part !== 0) {
      this.mouse.scroll(part);
      this.wheelTimer = setTimeout(() => this.repeatWheel(part, interval), interval);
      return;
    }
    const distance = this.movingGroup === 1 ? 0 : Math.abs(this.wheelOffset);
    if (distance > 10) this.mouse.scroll(this.wheelOffset < 0 ? 1 : -1);
    this.wheelTimer = setTimeout(() => this.repeatWheel(0, 0), distance > 10 ? Math.max(25, 160 - distance * 2.5) : 60);
  }
  private stopWheel(): void {
    if (this.wheelTimer >= 0) clearTimeout(this.wheelTimer);
    this.wheelTimer = -1; this.wheelOffset = 0; this.wheelHeld = false;
  }
  private showAllWindows(): void {
    if (this.state.platform === 'macos') this.controller?.chord(38, [17]);
    else this.controller?.chord(9, [91]);
  }
  private showDesktop(): void {
    if (this.state.platform === 'macos') this.controller?.chord(122, []);
    else this.controller?.chord(68, [91]);
  }
  private toggleKeyboard(): void { if (this.keyboard) this.closeKeyboard(); else this.openKeyboard(this.systemKeyboard); }
  private action(index: number): void {
    if (index === 0) { if (this.keyboard) this.closeKeyboard(); else this.openKeyboard(this.systemKeyboard); this.menu = ''; }
    if (index === 1) this.controller?.setRelative(!this.state.relative);
    if (index === 12) { this.release(); this.nativeTouch = !this.nativeTouch; }
    if (index === 2) {
      this.release();
      this.mouseVisible = !this.mouseVisible; this.menu = '';
    }
    if (index === 3) { this.state.modal = 'displays'; this.menu = ''; }
    if (index === 4) this.menu = 'video';
    if (index === 5) this.controller?.mute();
    if (index === 6) this.controller?.chooseFile();
    if (index === 7) this.menu = 'network';
    if (index === 8) this.controller?.sas();
    if (index === 9) { this.state.modal = 'clipboard'; this.menu = ''; }
    if (index === 10) this.controller?.togglePrivacy();
    if (index === 11 && this.state.ready) {
      this.controller?.release(); this.closeKeyboard(); this.menu = ''; this.gameActive = !this.gameActive;
    }
    this.applyViewport();
  }
  private labels(): string[] {
    return [tr("键盘"), this.state.relative ? tr("相对鼠标") : tr("绝对鼠标"), this.mouseVisible ? tr("收起鼠标") : tr("虚拟鼠标"), tr("显示器"), tr("画面设置"), this.state.muted ? tr("静音") : tr("声音"), tr("发送文件"), tr("网络状态"), 'Ctrl+Alt+Del', tr("剪贴板"), this.state.privacyButtonTitle, tr(this.gameActive ? "退出游戏模式" : "游戏模式"), tr("原生触控")];
  }
  private controlIds(): number[] {
    return [11, 12, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10].filter((index: number) =>
      (index !== 12 || this.state.supportsNativeTouch && !this.gameActive) &&
      (!this.nativeTouch || (index !== 1 && index !== 2)) && (index !== 11 || this.state.ready) && (!this.gameActive || index > 2) && (index !== 8 || this.state.platform === 'windows') && (index !== 10 || this.state.privacyVisible));
  }
  private icons(): string[] { return ['keyboard', 'mouse', 'mouse', 'display', 'sliders', this.state.muted ? 'muted' : 'audio', 'folder', 'chart', 'lock', 'clipboard', this.state.privacyEnabled ? 'eye_off' : 'eye', 'gamepad', 'mouse']; }
  private columns(): number { return this.viewHeight < 400 && this.viewWidth >= 400 ? 4 : 3; }
  private menuWidth(): number { return Math.max(1, Math.min(this.viewWidth - 16, this.columns() === 4 ? 380 : Math.max(280, Math.min(340, this.viewWidth - 160)))); }
  private menuX(): number { return Math.max(8, this.viewWidth - this.menuWidth() - 8); }
  private showMouseBar(): boolean {
    return !this.gameActive && !this.nativeTouch && this.mouseVisible && this.state.hasFrame;
  }
  private keyboardPosition(): TouchPoint {
    return { x: clamp(this.keyboardX, 8, this.viewWidth - this.keyboardWidth() - 8),
      y: clamp(this.keyboardY, 8, this.viewHeight - this.keyboardHeight - 8) };
  }
  private keyboardWidth(): number { return Math.max(1, Math.min(this.computerKeyboard ? 520 : 440, this.viewWidth - 16)); }
  private warningWidth(): number { return Math.max(1, Math.min(500, this.viewWidth - 24)); }
  private warningPosition(): TouchPoint {
    const gap = 12, width = this.warningWidth(), x = (this.viewWidth - width) / 2;
    const lowest = this.viewHeight - this.warningHeight - gap;
    const videoBottom = this.videoTop + this.videoHeight * (1 + this.zoom) / 2;
    let y = this.state.hasFrame ? Math.min(videoBottom + gap, lowest) : lowest;
    const obstacles: WarningObstacle[] = [];
    if (this.keyboard && !this.systemKeyboard) obstacles.push(this.keyboardRect());
    if (this.showMouseBar()) obstacles.push({ x: this.pairLeft() - 10, y: this.mouseButtonY(), width: 2 * mouseButtonSize + 40, height: mouseButtonSize });
    for (const control of obstacles.sort((a: WarningObstacle, b: WarningObstacle) => b.y - a.y)) {
      if (x < control.x + control.width && x + width > control.x &&
        y < control.y + control.height && y + this.warningHeight > control.y)
        y = control.y - this.warningHeight - gap;
    }
    return { x: x, y: Math.max(0, y) };
  }
  private keyboardTitle(key: string): string {
    switch (key) {
      case 'copy': return tr("复制");
      case 'paste': return tr("粘贴");
      case 'select_all': return tr("全选");
      case 'space': return tr("空格");
      case 'computer': return tr("电脑");
      case 'clipboard': return tr("剪贴板");
      case 'Win': return RemoteShortcuts.modifierName(91, this.state.platform);
      case 'Alt': return RemoteShortcuts.modifierName(18, this.state.platform);
      default: return this.shift && key.length === 1 ? key.toUpperCase() : key;
    }
  }
  private keyboardRows(): KeyRow[] {
    return this.computerKeyboard ? [
      { keys: ['Esc', 'F1', 'F2', 'F3', 'F4', 'F5', 'F6'] }, { keys: ['Tab', 'Ctrl', 'Alt', 'Win', '↑', '⌫'] },
      { keys: ['copy', 'paste', 'select_all', '←', '↓', '→'] }, { keys: ['ABC', 'space', 'Enter'] }
    ] : [{ keys: ['1','2','3','4','5','6','7','8','9','0'] }, { keys: ['q','w','e','r','t','y','u','i','o','p'] },
      { keys: ['a','s','d','f','g','h','j','k','l'] }, { keys: ['⇧','z','x','c','v','b','n','m','⌫'] },
      { keys: ['computer','clipboard','space','.','Enter'] }];
  }
  private keyboardKey(value: string): void {
    if (value === '⇧') { this.shift = !this.shift; return; }
    if (value === 'computer' || value === 'ABC') { this.computerKeyboard = value === 'computer'; return; }
    if (value === 'clipboard') { this.state.modal = 'clipboard'; return; }
    const modifier = value === 'Ctrl' ? 17 : value === 'Alt' ? 18 : value === 'Win' ? 91 : 0;
    if (modifier) { this.modifiers = this.modifiers.includes(modifier) ? this.modifiers.filter((m: number) => m !== modifier) : [...this.modifiers, modifier]; return; }
    if (value === 'copy' || value === 'paste' || value === 'select_all') { this.controller?.shortcut(value === 'copy' ? 67 : value === 'paste' ? 86 : 65); this.modifiers = []; this.shift = false; return; }
    const names = ['space','⌫','Enter','Esc','Tab','↑','↓','←','→']; const codes = [32,8,13,27,9,38,40,37,39];
    let code = names.includes(value) ? codes[names.indexOf(value)] : /^F[1-6]$/.test(value) ? 111 + Number(value.substring(1)) : 0;
    if (!code && this.modifiers.length) { const key = asciiKey(this.shift ? value.toUpperCase() : value); code = key & 255; if (key & 256) this.modifiers = [...this.modifiers, 16]; }
    if (code) { this.controller?.chord(code, this.modifiers); this.modifiers = []; }
    else this.controller?.text(this.shift ? value.toUpperCase() : value);
    this.shift = false;
  }
  private keyboardDrag(event: GestureEvent): void {
    this.keyboardX = clamp(this.keyboardOriginX + event.offsetX, 8, this.viewWidth - this.keyboardWidth() - 8);
    this.keyboardY = clamp(this.keyboardOriginY + event.offsetY, 8, Math.max(8, this.viewHeight - this.keyboardHeight - 8));
  }
  @Builder
  ResolutionMenu(modes: ResolutionMode[], displayId: number, displayKey: string) {
    Menu() {
      ForEach(modes, (mode: ResolutionMode) => {
        MenuItem({ content: resolutionLabel(mode) })
          .onClick(() => this.controller?.updateResolution(mode, displayId, displayKey))
      }, (mode: ResolutionMode) => resolutionLabel(mode))
    }
  }

  @Builder
  NetworkRow(title: string, traffic: Traffic | undefined) {
    Row({ space: 4 }) {
      Text(title).fontSize(11).minFontSize(8).maxFontSize(11).maxLines(1).fontWeight(title === tr("合计") ? 600 : 400).fontColor(MobileTheme.ink).width(48)
      Text(NetworkStatistics.rate(traffic?.inbound ?? -1)).fontSize(11).minFontSize(8).maxLines(1).layoutWeight(1).textAlign(TextAlign.End)
      Text(NetworkStatistics.rate(traffic?.outbound ?? -1)).fontSize(11).minFontSize(8).maxLines(1).layoutWeight(1).textAlign(TextAlign.End)
      Text(NetworkStatistics.loss(traffic?.loss ?? -1)).fontSize(11).width(46).textAlign(TextAlign.End)
    }.padding({ left: 4, right: 4 }).height(26).width('100%').borderRadius(5).backgroundColor(title === tr("合计") ? '#122E7ADB' : Color.Transparent)
  }
  @Builder
  NetworkDetail(label: string, value: string, encrypted: boolean = false) {
    Row({ space: 4 }) {
      Text(label).fontSize(12).fontColor(MobileTheme.secondary).layoutWeight(1)
      if (encrypted) { MobileIcon({ name: 'lock', iconExtent: 14, color: MobileTheme.green }) }
      Text(value).fontSize(12).fontColor(encrypted ? MobileTheme.green : MobileTheme.ink).textAlign(TextAlign.End)
    }.width('100%').constraintSize({ minHeight: 21 })
  }
  @Builder
  NetworkCodec(label: string, value: string) {
    Row({ space: 8 }) {
      Text(label).fontSize(12).fontColor(MobileTheme.secondary).maxLines(1)
      Text(value).fontSize(12).fontColor(MobileTheme.ink).textAlign(TextAlign.End).layoutWeight(1)
        .maxLines(1).textOverflow({ overflow: TextOverflow.MARQUEE })
        .marqueeOptions({ start: true, step: 0.5, loop: -1, fromStart: true })
    }.width('100%').constraintSize({ minHeight: 21 })
  }
  @Builder
  Menu() {
    Column({ space: 10 }) {
      Row({ space: 6 }) {
        if (this.menu !== 'controls') { MobileIconButton({ icon: 'back', label: tr("返回控制栏"), iconExtent: 30, iconSize: 19, action: () => this.menu = 'controls' }) }
        Row({ space: 6 }) {
          if (this.menu === 'controls') { Row() {}.width(6).height(6).borderRadius(3).backgroundColor(MobileTheme.green) }
          Text(this.menu === 'controls' ? tr("已连接") : this.menu === 'video' ? tr("画面设置") : tr("网络状态")).fontSize(14).fontWeight(600).fontColor(MobileTheme.ink)
        }.layoutWeight(1)
        MobileIconButton({ icon: 'close', label: tr("关闭控制栏"), iconExtent: 30, iconSize: 20, action: () => this.menu = '' })
      }.width('100%')
      Scroll() {
        Column({ space: 8 }) {
          if (this.menu === 'controls') {
            GridRow({ columns: this.columns(), gutter: 7 }) {
              ForEach(this.controlIds(), (index: number) => {
                GridCol() {
                  Column({ space: 4 }) {
                    MobileIcon({ name: this.icons()[index], iconExtent: 19 })
                    Text(this.labels()[index]).fontSize(10).minFontSize(8).maxFontSize(10).fontColor(MobileTheme.ink).maxLines(2).textAlign(TextAlign.Center)
                  }
                    .height(52).width('100%').justifyContent(FlexAlign.Center)
                    .backgroundColor(index === 12 && this.nativeTouch ? '#D5E7FF' : '#F0F0F2').borderRadius(10)
                    .enabled(index !== 10 || this.state.ready && this.state.privacyCanToggle)
                    .opacity(index === 10 && (!this.state.ready || !this.state.privacyCanToggle) ? 0.45 : 1)
                    .accessibilitySelected(index === 12 && this.nativeTouch || index === 10 && this.state.privacyEnabled)
                    .accessibilityText(index === 10 ? `${this.labels()[index]}，${this.state.privacyStatus}` : this.labels()[index]).accessibilityLevel('yes').onClick(() => this.action(index))
                }
              }, (index: number) => index.toString())
            }
            if (this.state.privacyFeedback) { Text(this.state.privacyFeedback).fontSize(11).fontColor(MobileTheme.secondary).width('100%') }
            if (this.state.transfer) { Text(this.state.transfer).fontSize(11).fontColor(MobileTheme.secondary).width('100%') }
            if (this.state.receivedPath) { Button(tr("保存收到的文件"), { type: ButtonType.Normal }).fontSize(14).fontColor(MobileTheme.blue).backgroundColor(Color.White).height(42).width('100%').onClick(() => this.controller?.saveFile()) }
          } else if (this.menu === 'video') {
            Text(tr("被控端分辨率")).fontSize(12).width('100%')
            Button(`${this.state.resolutionCurrent} ▾`, { type: ButtonType.Normal })
              .fontSize(13).fontColor(MobileTheme.ink).backgroundColor('#F0F0F2').borderRadius(7)
              .width('100%').height(34).enabled(this.state.resolutionEnabled)
              .bindMenu(this.ResolutionMenu(this.state.resolutionModes, this.state.selectedDisplay, this.state.resolutionKey))
            if (this.state.resolutionFeedback) { Text(this.state.resolutionFeedback).fontSize(12).fontColor(MobileTheme.secondary).width('100%') }
            Text(this.state.videoFeedback).fontSize(12).fontColor(MobileTheme.secondary).width('100%')
            Text(tr("画面质量")).fontSize(12).width('100%')
            MobileSegment({ labels: [tr("低"), tr("中"), tr("高")], selection: this.state.videoQuality,
              available: this.state.videoSupported, changed: (i: number) => this.controller?.updateVideo(0, i) })
            Text(tr("画面采集帧率")).fontSize(12).width('100%')
            MobileSegment({ labels: this.state.highFrameRate ? ['30 fps', '60 fps', '120 fps', '144 fps'] : ['30 fps', '60 fps'],
              selection: videoFrameRates.indexOf(this.state.videoRate),
              available: this.state.videoSupported, changed: (i: number) => this.controller?.updateVideo(1, videoFrameRates[i]) })
            Text(tr("画面偏好")).fontSize(12).width('100%')
            MobileSegment({ labels: [tr("帧率优先"), tr("画质优先"), tr("平衡")], selection: this.state.videoSelectedPreference,
              available: this.state.videoSupported, changed: (i: number) => this.controller?.updateVideo(2, i) })
          } else {
            Row({ space: 4 }) {
              Text('').width(48)
              Text(tr("接收")).fontSize(11).fontColor(MobileTheme.secondary).layoutWeight(1).textAlign(TextAlign.End)
              Text(tr("发送")).fontSize(11).fontColor(MobileTheme.secondary).layoutWeight(1).textAlign(TextAlign.End)
              Text(tr("丢包率")).fontSize(11).minFontSize(8).maxFontSize(11).maxLines(2).fontColor(MobileTheme.secondary).width(46).textAlign(TextAlign.End)
            }.padding({ left: 4, right: 4 }).height(24).width('100%')
            Column() {
              this.NetworkRow(tr("视频"), this.controller?.network.current(this.state.networkTime)?.video)
              this.NetworkRow(tr("音频"), this.controller?.network.current(this.state.networkTime)?.audio)
              this.NetworkRow(tr("数据"), this.controller?.network.current(this.state.networkTime)?.data)
              this.NetworkRow(tr("合计"), this.controller?.network.current(this.state.networkTime)?.total)
            }.width('100%')
            Divider().strokeWidth(0.5).color(MobileTheme.line).margin({ top: 2, bottom: 2 })
            this.NetworkDetail(tr("帧率"), `${this.controller?.network.fps(this.state.networkTime) ?? '—'} FPS`)
            this.NetworkDetail(tr("分辨率"), this.state.hasFrame ? `${this.state.width} × ${this.state.height}` : '—')
            this.NetworkDetail(tr("画面延时"), NetworkStatistics.delay(this.controller?.network.latency(this.state.networkTime) ?? -1))
            this.NetworkDetail(tr("连接延时（RTT）"), NetworkStatistics.delay(this.state.networkTime - (this.controller?.network.rttTime ?? 0) < 3000 ? this.controller?.network.rtt ?? -1 : -1))
            if (this.controller?.network.current(this.state.networkTime)?.mode === 0
              && this.controller?.network.report?.localEndpoint && this.controller?.network.report?.remoteEndpoint) {
              Row({ space: 4 }) {
                Text(tr("连接方式")).fontSize(12).fontColor(MobileTheme.secondary).layoutWeight(1)
                Text(tr("P2P 直连")).fontSize(12).fontColor(MobileTheme.blue)
                MobileIcon({ name: 'chevron', iconExtent: 13, color: MobileTheme.blue })
                  .rotate({ angle: this.endpointsExpanded ? 90 : 0 })
              }.width('100%').constraintSize({ minHeight: 28 })
                .onClick(() => { this.endpointsExpanded = !this.endpointsExpanded; })
                .onDisAppear(() => { this.endpointsExpanded = false; })
              if (this.endpointsExpanded) {
                this.NetworkCodec(tr("本端地址"), this.controller?.network.report?.localEndpoint || '—')
                this.NetworkCodec(tr("对端地址"), this.controller?.network.report?.remoteEndpoint || '—')
              }
            } else {
              this.NetworkDetail(tr("连接方式"), this.controller?.network.mode(this.state.networkTime) ?? '—')
            }
            this.NetworkDetail(tr("媒体加密"), this.controller?.network.current(this.state.networkTime) === undefined ? '—' : this.controller?.network.report?.srtp ? tr("SRTP 已启用") : tr("未启用"), this.controller?.network.current(this.state.networkTime)?.srtp === true)
            this.NetworkCodec(tr("被控端编码器"), this.controller?.network.remoteEncoder || '—')
            this.NetworkCodec(tr("控制端解码器"), this.controller?.network.report?.decoder || '—')
          }
        }.width('100%')
      }.constraintSize({ maxHeight: Math.max(48, this.viewHeight - 132) }).width('100%').scrollBar(BarState.Off)
      Button(tr("断开连接"), { type: ButtonType.Normal }).fontSize(14).fontColor(Color.White).width('100%').height(34).borderRadius(8).backgroundColor(MobileTheme.red)
        .onClick(() => { this.release(); this.state.modal = 'disconnect'; this.menu = ''; this.closeKeyboard(); })
    }.padding(12).width(this.menuWidth()).backgroundColor(Color.White).borderRadius(18)
      .border({ width: 0.5, color: MobileTheme.line }).shadow({ radius: 24, color: '#33000000', offsetY: 6 })
      .onAreaChange((_old: Area, next: Area) => this.menuHeight = Number(next.height))
      .position({ x: this.menuX(), y: Math.max(8, this.viewHeight - this.menuHeight - 8) })
  }
  @Builder
  Keyboard() {
    Column({ space: 3 }) {
      Stack() { Row() {}.width(32).height(4).backgroundColor(MobileTheme.secondary).borderRadius(2) }
        .width('100%').height(14).accessibilityText(tr('拖动键盘'))
        .gesture(PanGesture().onActionStart(() => { this.keyboardOriginX = this.keyboardX; this.keyboardOriginY = this.keyboardY; })
          .onActionUpdate((e: GestureEvent) => this.keyboardDrag(e)))
      Row({ space: 2 }) {
        Button(this.shortcutPanel ? 'ABC' : this.computerKeyboard ? 'ABC' : '⌘', { type: ButtonType.Normal })
          .width(44).height(44).fontSize(15).padding(0).fontColor(MobileTheme.ink).backgroundColor(Color.Transparent)
          .accessibilityText(tr(this.computerKeyboard || this.shortcutPanel ? '键盘' : '电脑键盘'))
          .onClick(() => { if (this.shortcutPanel) { this.shortcutPanel = false; this.computerKeyboard = false; } else this.computerKeyboard = !this.computerKeyboard; this.modifiers = []; })
        if (this.shortcutPanel) {
          Text(tr('快捷键')).layoutWeight(1).fontSize(14).textAlign(TextAlign.Center)
        } else {
          Scroll() {
            Row({ space: 4 }) {
              ForEach(this.pinnedShortcuts, (item: RemoteShortcut) => {
                Button(item.title(), { type: ButtonType.Normal }).height(44).constraintSize({ minWidth: 44 }).fontSize(13)
                  .padding({ left: 10, right: 10 }).fontColor(MobileTheme.ink).backgroundColor(Color.Transparent)
                  .accessibilityText(`${item.title()}, ${item.chord()}`).onClick(() => this.sendShortcut(item))
              }, (item: RemoteShortcut) => item.id)
            }
          }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).layoutWeight(1)
        }
        Button('•••', { type: ButtonType.Normal }).width(44).height(44).padding(0).fontColor(MobileTheme.ink).backgroundColor(Color.Transparent)
          .accessibilityText(tr('更多快捷键')).onClick(() => { this.shortcutPanel = !this.shortcutPanel; this.modifiers = []; })
        MobileIconButton({ icon: 'keyboard', label: tr('系统键盘'), iconExtent: 44, iconSize: 20, buttonFill: '#D1D6DE', action: () => this.openKeyboard(true) })
        MobileIconButton({ icon: 'close', label: tr('收起键盘'), iconExtent: 44, iconSize: 20, buttonFill: '#D1D6DE', action: () => this.closeKeyboard() })
      }.width('100%').height(44)
      if (this.shortcutPanel) {
        Column() {
          RemoteShortcutPanel({ store: this.shortcutStore, platform: RemoteShortcuts.platform(this.state.platform), revision: this.shortcutRevision,
            send: (item: RemoteShortcut) => this.sendShortcut(item), manage: () => this.manageShortcuts(), changed: () => this.refreshShortcuts() })
        }.width('100%').height(Math.min(230, Math.max(100, this.viewHeight - 88)))
      } else {
      Scroll() {
      Column({ space: 3 }) {
      ForEach(this.keyboardRows(), (row: KeyRow) => {
        Row({ space: 3 }) {
          ForEach(row.keys, (key: string) => {
            Text(this.keyboardTitle(key)).fontSize(key.length > 2 ? 11 : 14).minFontSize(8).maxFontSize(key.length > 2 ? 11 : 14).maxLines(1)
              .height(31).layoutWeight(key === 'space' ? 3 : 1).textAlign(TextAlign.Center).borderRadius(5).fontColor(MobileTheme.ink)
              .shadow({ radius: 0.5, color: '#33000000', offsetY: 1 })
              .backgroundColor((key === '⇧' && this.shift) || this.modifiers.includes(key === 'Ctrl' ? 17 : key === 'Alt' ? 18 : key === 'Win' ? 91 : -1) ? '#9BC7F7' : key.length > 1 || key === '⇧' ? '#AFB8C5' : '#FFFFFF')
              .accessibilityText(this.keyboardTitle(key)).accessibilityLevel('yes').onClick(() => this.keyboardKey(key))
          }, (key: string) => key)
        }.width('100%')
      })
      }.width('100%')
      }.width('100%').constraintSize({ maxHeight: Math.max(31, this.viewHeight - 88) }).scrollBar(BarState.Off)
      }
    }.padding(5).width(this.keyboardWidth()).backgroundColor('#D1D6DE').borderRadius(12)
      .shadow({ radius: 20, color: '#33000000', offsetY: 5 })
      .position(this.keyboardPosition())
      .onAreaChange((_old: Area, next: Area) => {
        this.keyboardHeight = Number(next.height);
        this.viewport.setKeyboardBounds({ x: Number(next.position.x), y: Number(next.position.y),
          width: Number(next.width), height: this.keyboardHeight });
        this.applyViewport();
      })
      .onDisAppear(() => { if (!this.keyboard) { this.viewport.setKeyboardBounds(); this.applyViewport(); } })
  }
  @Builder
  SystemKeyboardBar() {
    Row({ space: 2 }) {
      Button('⌘', { type: ButtonType.Normal }).width(36).height(36).fontSize(14).padding(0).fontColor('#FFFFFF').backgroundColor(Color.Transparent)
        .accessibilityText(tr('电脑键盘')).onClick(() => { this.computerKeyboard = true; this.openKeyboard(false); })
      Scroll() {
        Row({ space: 4 }) {
          ForEach(this.pinnedShortcuts, (item: RemoteShortcut) => {
            Button(item.title(), { type: ButtonType.Normal }).height(36).constraintSize({ minWidth: 36 }).fontSize(12)
              .padding({ left: 9, right: 9 }).fontColor('#FFFFFF').backgroundColor(Color.Transparent)
              .accessibilityText(`${item.title()}, ${item.chord()}`).onClick(() => this.sendShortcut(item))
          }, (item: RemoteShortcut) => item.id)
        }
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).layoutWeight(1)
      Button('•••', { type: ButtonType.Normal }).width(36).height(36).padding(0).fontColor('#FFFFFF').backgroundColor(Color.Transparent)
        .accessibilityText(tr('更多快捷键')).onClick(() => { this.openKeyboard(false); this.shortcutPanel = true; })
      MobileIconButton({ icon: 'close', label: tr('收起键盘'), iconExtent: 36, iconSize: 18, color: '#FFFFFF', buttonFill: '#00000000', action: () => this.closeKeyboard() })
    }.width('100%').height(systemBarHeight).padding({ left: 4, right: 4 }).backgroundColor('#D91C1C1E')
  }
  // 鼠标图标：白色鼠标外形加细边，这个按键对应的键用深蓝标出，键的外角和鼠标外形同心。
  // 外形用一个图形同时填色和描边：分开用背景色加边框时，圆角处背景会从边框外面露出来，看着有毛刺。
  @Builder
  MouseGlyph(button: number) {
    Stack({ alignContent: Alignment.TopStart }) {
      Rect({ width: 19, height: 27 }).radius(9.5).fill(glyphBody).stroke(glyphLine).strokeWidth(1).antiAlias(true).position({ x: 0.5, y: 0.5 })
      Row().width(7).height(10).backgroundColor(glyphKey)
        .borderRadius(button === 0 ? { topLeft: 5.5, topRight: 1.5, bottomLeft: 1.5, bottomRight: 1.5 } : { topLeft: 1.5, topRight: 5.5, bottomLeft: 1.5, bottomRight: 1.5 })
        .position({ x: button === 0 ? 2.5 : 10.5, y: 2.5 })
    }.width(20).height(28).hitTestBehavior(HitTestMode.None)
  }
  // Position and pressed state are read here from state, so the button follows the view when the keyboard opens and closes.
  @Builder
  MouseButton(button: number) {
    Stack() { this.MouseGlyph(button) }
      .width(mouseButtonSize).height(mouseButtonSize).borderRadius(mouseButtonSize / 2)
      .backgroundColor(this.buttonHeld(button) || this.movingGroup === 0 ? panelHeld : panelIdle)
      .position({ x: this.buttonX(button), y: this.mouseButtonY() })
      .accessibilityText(button === 0 ? tr("鼠标左键，按住后在画面上滑动可拖拽") : tr("鼠标右键"))
      .accessibilityLevel('yes').onTouch((event: TouchEvent) => this.buttonTouch(event, button))
  }
  private buttonHeld(button: number): boolean { return button === 0 ? this.leftHeld : this.rightHeld; }
  private buttonX(button: number): number { return this.pairLeft() + (button === 0 ? 0 : mouseButtonSize + 8); }
  // Each group sits at its default place plus the dragged offset, kept inside the view.
  private pairLeft(): number { return clamp(10 + this.pairShiftX, 0, Math.max(0, this.viewWidth - 2 * mouseButtonSize - 8)); }
  private mouseButtonY(): number {
    return clamp(this.viewHeight - mouseButtonSize - 10 + this.pairShiftY, 0, Math.max(0, this.viewHeight - mouseButtonSize));
  }
  private wheelY0(): number { return clamp(this.viewHeight * 0.58 - wheelHeight / 2, 8, Math.max(8, this.viewHeight - wheelHeight - mouseButtonSize - 22)); }
  private wheelLeft(): number {
    return clamp(this.viewWidth - wheelWidth - 10 + this.wheelShiftX, 0, Math.max(0, this.viewWidth - wheelWidth));
  }
  private wheelTop(): number { return clamp(this.wheelY0() + this.wheelShiftY, 0, Math.max(0, this.viewHeight - wheelHeight)); }
  // Stores where the groups ended up, as offsets from their default places, so a drag past the edge does not pile up.
  private saveControlPlaces(): void {
    this.pairShiftX = this.pairLeft() - 10; this.pairShiftY = this.mouseButtonY() - (this.viewHeight - mouseButtonSize - 10);
    this.wheelShiftX = this.wheelLeft() - (this.viewWidth - wheelWidth - 10); this.wheelShiftY = this.wheelTop() - this.wheelY0();
    const store = this.controller?.store;
    store?.put('mousePairShiftX', this.pairShiftX); store?.put('mousePairShiftY', this.pairShiftY);
    store?.put('mouseWheelShiftX', this.wheelShiftX); store?.put('mouseWheelShiftY', this.wheelShiftY);
  }
  @Builder
  MouseButtons() {
    this.MouseButton(0)
    this.MouseButton(2)
    Column() {
      // 上下两端是点按键，方向和拖滑块相反：拖滑块像拨滚轮，点按键像按方向键
      Stack({ alignContent: Alignment.Top }) {
        Polyline({ width: 11, height: 6 }).points([[1, 5], [5.5, 1], [10, 5]]).stroke('#FFFFFF').strokeWidth(1.7).fillOpacity(0)
          .strokeLineCap(LineCapStyle.Round).strokeLineJoin(LineJoinStyle.Round).margin({ top: 12 })
      }.width(wheelWidth).layoutWeight(1)
        .accessibilityText(tr("向上滚动")).accessibilityLevel('yes').onTouch((event: TouchEvent) => this.wheelTouch(event, -1))
      Stack() {
        Stack() {
          Rect({ width: wheelWidth - 1, height: wheelThumb - 1 }).radius(9.5).fill(glyphBody).stroke(glyphLine).strokeWidth(1).antiAlias(true)
          Column({ space: 3.5 }) {
            Row().width(8).height(1.4).borderRadius(0.7).backgroundColor(glyphKey)
            Row().width(8).height(1.4).borderRadius(0.7).backgroundColor(glyphKey)
          }
        }.width(wheelWidth).height(wheelThumb).translate({ y: this.wheelOffset })
      }.width(wheelWidth).height(wheelThumb)
        .accessibilityText(tr("滚轮，按住上下拖动")).accessibilityLevel('yes').onTouch((event: TouchEvent) => this.wheelTouch(event, 0))
      Stack({ alignContent: Alignment.Bottom }) {
        Polyline({ width: 11, height: 6 }).points([[1, 1], [5.5, 5], [10, 1]]).stroke('#FFFFFF').strokeWidth(1.7).fillOpacity(0)
          .strokeLineCap(LineCapStyle.Round).strokeLineJoin(LineJoinStyle.Round).margin({ bottom: 12 })
      }.width(wheelWidth).layoutWeight(1)
        .accessibilityText(tr("向下滚动")).accessibilityLevel('yes').onTouch((event: TouchEvent) => this.wheelTouch(event, 1))
    }.width(wheelWidth).height(wheelHeight).borderRadius(wheelWidth / 2)
      .backgroundColor(this.movingGroup === 1 ? panelHeld : panelIdle)
      .position({ x: this.wheelLeft(), y: this.wheelTop() })
  }
  @Builder
  ToolbarItem(icon: string, label: string, active: boolean, action: () => void) {
    Column({ space: 2 }) {
      MobileIcon({ name: icon, iconExtent: 19, color: active ? '#6FA8FF' : '#FFFFFF' })
      Text(label).fontSize(10).maxLines(1).minFontSize(8).maxFontSize(10).fontColor(active ? '#6FA8FF' : '#FFFFFF')
    }.layoutWeight(1).height('100%').justifyContent(FlexAlign.Center)
      .accessibilityText(label).accessibilityLevel('yes').onClick(action)
  }
  @Builder
  Toolbar() {
    Row() {
      this.ToolbarItem('windows', tr("展示所有窗口"), false, () => this.showAllWindows())
      this.ToolbarItem('desktop', tr("显示桌面"), false, () => this.showDesktop())
      this.ToolbarItem('keyboard', tr("键盘"), this.keyboard, () => { this.menu = ''; this.toggleKeyboard(); })
      this.ToolbarItem('actions', tr("操作"), this.menu !== '', () => { this.menu = this.menu ? '' : 'controls'; })
    }.width('100%').height(toolbarHeight).backgroundColor('#D91C1C1E')
  }
  @Builder
  PrivacyWarning() {
    Row() {
      MobileIcon({ name: 'eye', iconExtent: 20, color: '#FFC56D' })
      Text(this.state.privacyWarning).fontSize(14).fontColor(Color.White).layoutWeight(1)
        .padding({ left: 10, top: 9, bottom: 9 })
      MobileIconButton({ icon: 'close', label: tr("知道了"), iconExtent: 48, iconSize: 16,
        color: '#D4D6DA', buttonFill: '#00000000', action: () => this.controller?.dismissPrivacyWarning() })
    }.width(this.warningWidth()).padding({ left: 14 }).backgroundColor('#F224262B').borderRadius(14)
      .border({ width: 1, color: '#46494F' })
      .onAreaChange((_old: Area, area: Area) => { this.warningHeight = Number(area.height); })
      .position(this.warningPosition()).onClick(() => {})
  }
  build() {
    Column() {
    Stack({ alignContent: Alignment.TopStart }) {
      XComponent({ id: 'mobileVideo', type: XComponentType.SURFACE, controller: this.surface })
        .width(this.videoWidth).height(this.videoHeight).position({ x: this.videoLeft, y: this.videoTop })
        .scale({ x: this.zoom, y: this.zoom }).onLoad(() => this.controller?.surface(this.surface.getXComponentSurfaceId(), this.surface))
        .onDestroy(() => this.controller?.surface('0'))
      if (!this.state.hasFrame) {
        Column({ space: 12 }) {
          LoadingProgress().width(32).height(32).color(Color.White)
          Text(tr("等待远端画面…")).fontSize(14).fontColor(Color.White)
        }.padding(20).constraintSize({ minWidth: 200 }).backgroundColor('#B0202024').borderRadius(14)
          .position({ x: (this.viewWidth - 200) / 2, y: (this.viewHeight - 104) / 2 }).hitTestBehavior(HitTestMode.None)
      }
      Column() {}.width('100%').height('100%').focusable(!this.shortcutManager).enabled(!this.shortcutManager).defaultFocus(true)
        .onTouch((e: TouchEvent) => { if (!this.gameActive) this.touch(e); }).onMouse((e: MouseEvent) => { if (!this.gameActive) this.physicalMouse(e); })
        .onAxisEvent((event: AxisEvent) => {
          if (this.gameActive || !this.viewport.contains(event.x, event.y)) return;
          this.mouse.move(this.viewport.x(event.x), this.viewport.y(event.y));
          this.mouse.scroll(-event.getVerticalAxisValue());
          this.mouse.scroll(event.getHorizontalAxisValue(), true);
        })
        .onKeyEvent((e: KeyEvent) => { if (this.shortcutManager) return false; if (e.type === KeyType.Down || e.type === KeyType.Up) { this.controller?.physicalKey(e.keyCode, e.type === KeyType.Down); return true; } return false; })
        .onBlur(() => this.controller?.release())
        .accessibilityText(tr("远程桌面：轻触点击、长按右键、双指捏合缩放、放大后双指拖动画面，原始比例下双指滚动"))
      if (this.gameActive) {
        if (!this.menu && !this.state.modal && this.state.hasFrame) {
          MobileGamePad({ controller: this.controller, viewWidth: this.viewWidth, viewHeight: this.viewHeight, resetRevision: this.gameReset })
        }
      }
      if (!this.gameActive || !this.state.supportsRelativeMouse) {
        RemotePointer({ name: this.pointerIcon() })
          .position({ x: this.cursorX - remotePointerHotspot(this.pointerIcon())[0], y: this.cursorY - remotePointerHotspot(this.pointerIcon())[1] })
          .hitTestBehavior(HitTestMode.None)
      }
      if (this.state.ready && this.state.privacyWarning) { this.PrivacyWarning() }
      if (this.menu) { Column() {}.width('100%').height('100%').onClick(() => this.menu = '') }
      if (this.keyboard && !this.systemKeyboard) { this.Keyboard() }
      if (this.showMouseBar() && !this.keyboard) { this.MouseButtons() }
      if (this.menu) { this.Menu() }
      if (this.shortcutManager) {
        RemoteShortcutManager({ store: this.shortcutStore, platform: RemoteShortcuts.platform(this.state.platform),
          changed: () => this.refreshShortcuts(), close: () => { this.shortcutManager = false; this.refreshShortcuts(); } })
      }
    }.width('100%').height(this.videoAreaHeight()).backgroundColor(Color.Black).clip(true)
      .onAreaChange((_old: Area, next: Area) => {
        this.viewGlobal = { x: Number(next.globalPosition.x), y: Number(next.globalPosition.y) };
        this.release(); this.viewWidth = Number(next.width); this.viewHeight = Number(next.height); this.fit();
        this.keyboardX = clamp(this.keyboardX, 8, this.viewWidth - this.keyboardWidth() - 8);
      })
      // 系统键盘弹出时，这条栏贴在输入法上方代替工具栏
      if (this.keyboard && this.systemKeyboard) { this.SystemKeyboardBar() } else { this.Toolbar() }
      if (this.imeOverlap() > 0) { Row().width('100%').height(this.imeOverlap()) }
    }.width('100%').height('100%').backgroundColor(Color.Black)
      .onAreaChange((_old: Area, next: Area) => {
        this.rootHeight = Number(next.height); this.rootGlobalY = Number(next.globalPosition.y); this.fit();
      })
  }
}

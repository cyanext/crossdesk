import { inputMethod } from '@kit.IMEKit';
import { BusinessError } from '@kit.BasicServicesKit';

export interface SystemKeyboardSink {
  text: (text: string) => void;
  key: (code: number) => void;
  hidden: () => void;
}

// Binds the system input method directly to the remote session, without a local text field.
// The IME keeps pinyin composition and candidates to itself; only committed text reaches
// insertText, so the remote side receives finished characters and edit keys.
export class RemoteSystemKeyboard {
  private sink: SystemKeyboardSink;
  private controller?: inputMethod.InputMethodController;
  private generation: number = 0;
  private attached: boolean = false;

  constructor(sink: SystemKeyboardSink) { this.sink = sink; }

  // Resolves to '' once the input method is bound, or to the step and error code that failed.
  async open(): Promise<string> {
    const generation = ++this.generation;
    const config: inputMethod.TextConfig = {
      inputAttribute: { textInputType: inputMethod.TextInputType.TEXT, enterKeyType: inputMethod.EnterKeyType.UNSPECIFIED }
    };
    let failure = '';
    // The window may still be taking focus right after a menu closes, so attaching gets a few tries.
    for (let attempt = 0; attempt < 3; attempt++) {
      if (attempt > 0) await new Promise<void>((resolve: () => void) => setTimeout(resolve, 150));
      if (generation !== this.generation) return 'cancelled';
      let step = 'attach';
      try {
        const controller = this.controller ?? inputMethod.getController();
        this.controller = controller;
        await controller.attach(true, config);
        if (generation !== this.generation) { this.release(controller); return 'cancelled'; }
        // The event subscriptions throw 12800009 unless the client is already attached.
        step = 'listen';
        this.listen(controller);
        this.attached = true;
        return '';
      } catch (error) {
        failure = `${step} ${(error as BusinessError).code}`;
        if (generation === this.generation && this.controller) this.release(this.controller);
      }
    }
    return failure;
  }

  // Attaching does not always raise the panel; ask for it again.
  show(): void {
    this.controller?.showTextInput().catch(() => {});
  }

  close(): void {
    this.generation++;
    if (this.controller) this.release(this.controller);
  }

  private release(controller: inputMethod.InputMethodController): void {
    this.attached = false;
    try { controller.off('insertText'); } catch { /* Not registered. */ }
    try { controller.off('deleteLeft'); } catch { /* Not registered. */ }
    try { controller.off('deleteRight'); } catch { /* Not registered. */ }
    try { controller.off('sendFunctionKey'); } catch { /* Not registered. */ }
    try { controller.off('moveCursor'); } catch { /* Not registered. */ }
    try { controller.off('sendKeyboardStatus'); } catch { /* Not registered. */ }
    try { controller.off('getLeftTextOfCursor'); } catch { /* Not registered. */ }
    try { controller.off('getRightTextOfCursor'); } catch { /* Not registered. */ }
    try { controller.off('getTextIndexAtCursor'); } catch { /* Not registered. */ }
    controller.detach().catch(() => {});
  }

  private listen(controller: inputMethod.InputMethodController): void {
    const generation = this.generation;
    const live = (): boolean => generation === this.generation;
    controller.on('insertText', (text: string) => { if (live() && text) this.sink.text(text); });
    controller.on('deleteLeft', (length: number) => {
      if (!live()) return;
      for (let i = 0; i < Math.min(Math.max(length, 1), 64); i++) this.sink.key(8);
    });
    controller.on('deleteRight', (length: number) => {
      if (!live()) return;
      for (let i = 0; i < Math.min(Math.max(length, 1), 64); i++) this.sink.key(46);
    });
    controller.on('sendFunctionKey', () => { if (live()) this.sink.key(13); });
    controller.on('moveCursor', (direction: inputMethod.Direction) => {
      if (!live()) return;
      if (direction === inputMethod.Direction.CURSOR_UP) this.sink.key(38);
      else if (direction === inputMethod.Direction.CURSOR_DOWN) this.sink.key(40);
      else if (direction === inputMethod.Direction.CURSOR_LEFT) this.sink.key(37);
      else if (direction === inputMethod.Direction.CURSOR_RIGHT) this.sink.key(39);
    });
    controller.on('sendKeyboardStatus', (status: inputMethod.KeyboardStatus) => {
      if (live() && this.attached && status === inputMethod.KeyboardStatus.HIDE) this.sink.hidden();
    });
    // The remote document is not mirrored locally, so the IME sees an empty field.
    controller.on('getLeftTextOfCursor', (): string => '');
    controller.on('getRightTextOfCursor', (): string => '');
    controller.on('getTextIndexAtCursor', (): number => 0);
  }
}

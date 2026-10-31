type TextFile = { name: string; text: string };

type FileInput = {
  type: string;
  accept: string;
  files: { item(index: number): { name: string; text(): Promise<string> } | null } | null;
  click(): void;
  onchange: (() => void) | null;
};

export function pickTextFile(): Promise<TextFile | undefined> {
  const document = (globalThis as { document?: { createElement(tag: string): FileInput } }).document;
  if (!document) return Promise.resolve(undefined);
  return new Promise((resolve) => {
    const input = document.createElement("input");
    input.type = "file";
    input.accept = ".txt,.json,text/plain,application/json";
    input.onchange = () => {
      const file = input.files?.item(0);
      if (!file) {
        resolve(undefined);
        return;
      }
      void file.text().then((text) => resolve({ name: file.name, text }));
    };
    input.click();
  });
}

export function downloadText(filename: string, contents: string, type: string): void {
  const document = (
    globalThis as {
      document?: {
        createElement(tag: string): { href: string; download: string; click(): void };
      };
      URL?: { createObjectURL(blob: Blob): string; revokeObjectURL(url: string): void };
    }
  ).document;
  const urlApi = (globalThis as { URL?: { createObjectURL(blob: Blob): string; revokeObjectURL(url: string): void } }).URL;
  if (!document || !urlApi) return;
  const blob = new Blob([contents], { type });
  const url = urlApi.createObjectURL(blob);
  const anchor = document.createElement("a");
  anchor.href = url;
  anchor.download = filename;
  anchor.click();
  urlApi.revokeObjectURL(url);
}

export type Photo = {
  name: string;
  mime: string;
  bytes: Uint8Array;
  previewUrl: string;
};

export function takePhoto(): Promise<Photo | undefined> {
  const document = (globalThis as { document?: Document }).document;
  if (!document) return Promise.resolve(undefined);
  return new Promise((resolve) => {
    const input = document.createElement("input");
    input.type = "file";
    input.accept = "image/*";
    input.capture = "environment";
    input.onchange = () => {
      const file = input.files?.[0];
      if (!file) {
        resolve(undefined);
        return;
      }
      void file.arrayBuffer().then((buffer) => {
        resolve({
          name: file.name || "bill.jpg",
          mime: file.type || "image/jpeg",
          bytes: new Uint8Array(buffer),
          previewUrl: URL.createObjectURL(file),
        });
      });
    };
    input.click();
  });
}

export function downloadText(filename: string, contents: string, type: string): void {
  const document = (globalThis as { document?: Document }).document;
  if (!document) return;
  const blob = new Blob([contents], { type });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement("a");
  anchor.href = url;
  anchor.download = filename;
  anchor.click();
  URL.revokeObjectURL(url);
}

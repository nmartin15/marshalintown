import type { Confidence, FieldRead, ReadField } from "./types.js";

export function fieldConfidence(
  line: { confidence: Confidence; reads?: FieldRead[] },
  field: ReadField,
): Confidence {
  const read = line.reads?.find((item) => item.field === field);
  return read?.confidence ?? line.confidence;
}

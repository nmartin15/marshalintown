export const manifestPath = "manifest.json";
export const profilePath = "profile.json";
export const activityPath = "activity.jsonl";

export function casePath(caseId: string): string {
  return `cases/${caseId}/case.json`;
}

export function casePrefix(caseId: string): string {
  return `cases/${caseId}/`;
}

export function documentPath(caseId: string, documentId: string): string {
  return `cases/${caseId}/documents/${documentId}.json`;
}

export function blobPath(caseId: string, documentId: string): string {
  return `cases/${caseId}/blobs/${documentId}`;
}

export function pageRecordPath(caseId: string, pageId: string): string {
  return `cases/${caseId}/pages/${pageId}.json`;
}

export function pageBlobPath(caseId: string, pageId: string): string {
  return `cases/${caseId}/page-blobs/${pageId}`;
}

export function tokensPath(caseId: string, extractionId: string): string {
  return `cases/${caseId}/ocr/${extractionId}.json`;
}

export function extractionPath(caseId: string, extractionId: string): string {
  return `cases/${caseId}/extractions/${extractionId}.json`;
}

export function correctionsPath(caseId: string): string {
  return `cases/${caseId}/corrections.json`;
}

export function assertionsPath(caseId: string): string {
  return `cases/${caseId}/assertions.json`;
}

export function runPath(caseId: string, runId: string): string {
  return `cases/${caseId}/runs/${runId}.json`;
}

export function actionPath(caseId: string, actionId: string): string {
  return `cases/${caseId}/actions/${actionId}.json`;
}

export function jobsPath(caseId: string): string {
  return `cases/${caseId}/jobs.json`;
}

export function disclosuresPath(caseId: string): string {
  return `cases/${caseId}/disclosures.json`;
}

export function lineId(documentId: string, lineNumber: number): string {
  return `${documentId}:L${lineNumber}`;
}

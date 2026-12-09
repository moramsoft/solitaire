import fs from 'fs';
import os from 'os';
import path from 'path';
import { fileURLToPath } from 'url';
import { google } from 'googleapis';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

export const PROJECT_ROOT = path.resolve(__dirname, '../..');

/**
 * Dynamically reads Android applicationId from android/app/build.gradle.kts
 * and versionName/versionCode from pubspec.yaml.
 */
export function readAppMetadata() {
  const gradlePath = path.join(PROJECT_ROOT, 'android/app/build.gradle.kts');
  const pubspecPath = path.join(PROJECT_ROOT, 'pubspec.yaml');

  const gradleText = fs.readFileSync(gradlePath, 'utf8');
  const appIdMatch = gradleText.match(/applicationId\s*=\s*"([^"]+)"/);
  if (!appIdMatch) {
    throw new Error('Could not parse applicationId from android/app/build.gradle.kts');
  }

  const pubspecText = fs.readFileSync(pubspecPath, 'utf8');
  const versionMatch = pubspecText.match(/^version:\s*(\d+\.\d+\.\d+)\+(\d+)/m);
  if (!versionMatch) {
    throw new Error('Could not parse version (X.Y.Z+N) from pubspec.yaml');
  }

  return {
    packageName: appIdMatch[1],
    versionName: versionMatch[1],
    versionCode: Number(versionMatch[2]),
    versionFull: `${versionMatch[1]}+${versionMatch[2]}`
  };
}

/**
 * Resolves the Google Play service account JSON key without storing secrets in Git.
 */
export function resolveServiceAccountKeyPath() {
  const candidates = [
    process.env.GOOGLE_PLAY_KEY_FILE,
    path.join(os.homedir(), '.android/moramsoft-play-service-account.json'),
    path.join(PROJECT_ROOT, 'play-service-account.json'),
    path.join(PROJECT_ROOT, 'play-key.json'),
    path.join(PROJECT_ROOT, 'service-account.json')
  ].filter(Boolean);

  const found = candidates.find((p) => fs.existsSync(p));
  if (!found) {
    throw new Error(
      `Google Play service account key not found. Checked:\n- ${candidates.join('\n- ')}`
    );
  }
  return found;
}

/**
 * Creates an authenticated Google Play Developer Publishing API v3 client.
 */
export function createPlayPublisherClient() {
  const keyFile = resolveServiceAccountKeyPath();
  const auth = new google.auth.GoogleAuth({
    keyFile,
    scopes: ['https://www.googleapis.com/auth/androidpublisher']
  });
  return {
    keyFile,
    api: google.androidpublisher({ version: 'v3', auth })
  };
}

/**
 * Commits an edit, defaulting to changesNotSentForReview=true unless sendForReview is set,
 * and gracefully falling back if Play Console rejects changesNotSentForReview on a draft app.
 */
export async function commitEditSafely(api, packageName, editId, { sendForReview = false } = {}) {
  const params = { packageName, editId };
  if (!sendForReview) {
    params.changesNotSentForReview = true;
  }

  try {
    return await api.edits.commit(params);
  } catch (err) {
    const apiMessage = err?.response?.data?.error?.message || err?.message || '';
    if (!sendForReview && apiMessage.includes('changesNotSentForReview')) {
      return await api.edits.commit({ packageName, editId });
    }
    throw err;
  }
}

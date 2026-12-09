#!/usr/bin/env node
/**
 * BigType Solitaire — Google Play Console Automated Deployment Script
 *
 * Uploads the versioned signed AAB (dist/<packageName>-v<versionName>+<versionCode>.aab)
 * via Google Play Developer Publishing API v3 and assigns it to the target track.
 *
 * Usage:
 *   node scripts/playstore/deploy-playstore.mjs --track=internal --status=draft --skip-build
 *   node scripts/playstore/deploy-playstore.mjs --track=internal --status=draft
 *   node scripts/playstore/deploy-playstore.mjs --track=production --status=completed
 */

import fs from 'fs';
import path from 'path';
import { execFileSync } from 'child_process';
import {
  PROJECT_ROOT,
  commitEditSafely,
  createPlayPublisherClient,
  readAppMetadata
} from './play_auth.mjs';

const args = process.argv.slice(2);
const trackArg = args.find((a) => a.startsWith('--track='));
const statusArg = args.find((a) => a.startsWith('--status='));
const aabArg = args.find((a) => a.startsWith('--aab='));
const skipBuild = args.includes('--skip-build');
const sendForReview = args.includes('--send-for-review');

let targetTrack = trackArg ? trackArg.split('=')[1] : 'internal';
if (targetTrack === 'closed' || targetTrack === 'closed-testing') targetTrack = 'alpha';
if (targetTrack === 'open' || targetTrack === 'open-testing') targetTrack = 'beta';

const ALLOWED_TRACKS = new Set(['internal', 'alpha', 'beta', 'production']);
if (!ALLOWED_TRACKS.has(targetTrack)) {
  console.error(`Unsupported track '${targetTrack}'. Use internal, alpha, beta, or production.`);
  process.exit(1);
}

const releaseStatus = statusArg ? statusArg.split('=')[1] : 'draft';
const ALLOWED_STATUSES = new Set(['draft', 'completed', 'halted', 'inProgress']);
if (!ALLOWED_STATUSES.has(releaseStatus)) {
  console.error(`Unsupported status '${releaseStatus}'. Use draft, completed, halted, or inProgress.`);
  process.exit(1);
}

function buildReleaseNotes(versionName) {
  return [
    {
      language: 'en-US',
      text: `BigType Solitaire ${versionName}:
• Large-print Klondike Solitaire with adjustable card sizes and 4-Color Deck option
• Draw 1 & Draw 3 modes with Winnable and Classic Random deals
• Offline Daily Challenge calendar, Statistics, Quests, and gentle Undo/Hint helpers`
    },
    {
      language: 'ko-KR',
      text: `BigType Solitaire ${versionName} 출시:
• 눈이 편한 큰 글씨/큰 카드 UI 및 4색 덱, 카드 크기 조절 기능
• 1장/3장 뽑기 및 풀 수 있는 패(Winnable) / 클래식 랜덤 딜 모드
• 오프라인 오늘의 도전(Daily Challenge), 통계, 퀘스트, 간편 되돌리기 및 힌트 지원`
    }
  ];
}

async function run() {
  if (!skipBuild) {
    console.log('[1/3] Building & verifying signed release AAB via scripts/build_release.sh...');
    execFileSync(path.join(PROJECT_ROOT, 'scripts/build_release.sh'), ['aab'], {
      cwd: PROJECT_ROOT,
      stdio: 'inherit'
    });
  } else {
    console.log('[1/3] Skipping local build (--skip-build).');
  }

  const { packageName, versionName, versionCode, versionFull } = readAppMetadata();
  const expectedAab = aabArg
    ? path.resolve(PROJECT_ROOT, aabArg.split('=')[1])
    : path.join(PROJECT_ROOT, 'dist', `${packageName}-v${versionFull}.aab`);

  if (!fs.existsSync(expectedAab)) {
    throw new Error(
      `Release AAB not found at ${expectedAab}. Run ./scripts/build_release.sh aab first.`
    );
  }

  const sizeMb = (fs.statSync(expectedAab).size / (1024 * 1024)).toFixed(2);
  console.log(`\n[2/3] Bundle ready: ${path.basename(expectedAab)} (${sizeMb} MB)`);
  console.log(`      Package: ${packageName}, Version: ${versionName} (${versionCode})`);
  console.log(`      Track: ${targetTrack} (status=${releaseStatus})`);

  const { keyFile, api } = createPlayPublisherClient();
  console.log(`      Service account key: ${keyFile}`);

  console.log('\n[3/3] Opening Google Play Console Edit...');
  const editRes = await api.edits.insert({ packageName });
  const editId = editRes.data.id;
  console.log(`   - Edit ID: ${editId}`);

  try {
    const existingRes = await api.edits.bundles.list({ packageName, editId });
    const existing = (existingRes.data.bundles || []).find(
      (b) => Number(b.versionCode) === versionCode
    );

    let uploadedVersionCode;
    if (existing) {
      uploadedVersionCode = existing.versionCode;
      console.log(`   - Reusing already-uploaded bundle versionCode=${uploadedVersionCode}`);
    } else {
      console.log('   - Uploading AAB binary to Play Console...');
      const uploadRes = await api.edits.bundles.upload({
        packageName,
        editId,
        media: {
          mimeType: 'application/octet-stream',
          body: fs.createReadStream(expectedAab)
        }
      });
      uploadedVersionCode = uploadRes.data.versionCode;
      console.log(`   - Uploaded AAB cleanly (versionCode=${uploadedVersionCode})`);
    }

    await api.edits.tracks.update({
      packageName,
      editId,
      track: targetTrack,
      requestBody: {
        track: targetTrack,
        releases: [
          {
            name: `${versionName} (${uploadedVersionCode})`,
            versionCodes: [String(uploadedVersionCode)],
            status: releaseStatus,
            releaseNotes: buildReleaseNotes(versionName)
          }
        ]
      }
    });
    console.log(`   - Assigned versionCode ${uploadedVersionCode} to track '${targetTrack}' (${releaseStatus})`);

    await api.edits.validate({ packageName, editId });
    console.log('   - Edit validation passed');

    const commitRes = await commitEditSafely(api, packageName, editId, { sendForReview });
    console.log(`   - Committed! (Commit ID: ${commitRes.data.id})`);

    // Read-back verify track
    const verifyEdit = await api.edits.insert({ packageName });
    const verifyEditId = verifyEdit.data.id;
    try {
      const trackInfo = await api.edits.tracks.get({
        packageName,
        editId: verifyEditId,
        track: targetTrack
      });
      console.log('\nTrack read-back:', JSON.stringify(trackInfo.data, null, 2));
    } finally {
      await api.edits.delete({ packageName, editId: verifyEditId });
    }
  } catch (err) {
    try {
      await api.edits.delete({ packageName, editId });
    } catch {}
    throw err;
  }
}

run().catch((err) => {
  console.error('\nGoogle Play API Deployment Failed:');
  if (err.response?.data?.error) {
    console.error(JSON.stringify(err.response.data.error, null, 2));
  } else {
    console.error(err);
  }
  process.exit(1);
});

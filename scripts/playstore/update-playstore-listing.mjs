#!/usr/bin/env node
/**
 * Update Google Play Console Store Listings (en-US, ko-KR)
 * including Title, Short Description, Full Description, Store Icon (512x512),
 * Feature Graphic (1024x500), and 5 Promo Phone Screenshots (1080x1920).
 *
 * Usage:
 *   node scripts/playstore/update-playstore-listing.mjs --dry-run
 *   node scripts/playstore/update-playstore-listing.mjs --text-only
 *   node scripts/playstore/update-playstore-listing.mjs --icon-only
 *   node scripts/playstore/update-playstore-listing.mjs --feature-only
 *   node scripts/playstore/update-playstore-listing.mjs --screenshots-only
 *   node scripts/playstore/update-playstore-listing.mjs --locale=en-US
 *   node scripts/playstore/update-playstore-listing.mjs
 */

import fs from 'fs';
import path from 'path';
import {
  PROJECT_ROOT,
  commitEditSafely,
  createPlayPublisherClient,
  readAppMetadata
} from './play_auth.mjs';

const STORE_DIR = path.join(PROJECT_ROOT, 'store_assets/google_play');
const ICON_PATH = path.join(STORE_DIR, 'icon_512.png');
const FEATURE_PATH = path.join(STORE_DIR, 'feature_graphic_1024x500.png');
const PROMO_SCREENSHOTS_DIR = path.join(STORE_DIR, 'screenshots_promo');
const PROMO_SCREENSHOT_FILES = [
  '01_hero_large_print.png',
  '02_illustrated_decks.png',
  '03_visual_comfort.png',
  '04_daily_offline.png',
  '05_play_at_your_pace.png'
];

const args = process.argv.slice(2);
const dryRun = args.includes('--dry-run');
const textOnly = args.includes('--text-only');
const iconOnly = args.includes('--icon-only');
const featureOnly = args.includes('--feature-only');
const screenshotsOnly = args.includes('--screenshots-only');
const sendForReview = args.includes('--send-for-review');
const localeArg = args.find((a) => a.startsWith('--locale='));
const targetLocale = localeArg ? localeArg.split('=')[1] : null;

export const LISTINGS = {
  'en-US': {
    title: 'BigType Solitaire',
    shortDescription:
      'Large print Klondike Solitaire with big cards, offline play, and daily deals.',
    fullDescription: `BigType Solitaire is classic Klondike Solitaire built from the ground up for effortless reading and calm, comfortable play.

If tiny card numbers, cluttered menus, or sudden pop-up ads ever get in the way of a relaxing game, BigType Solitaire keeps everything clean, legible, and completely offline.

DESIGNED FOR VISUAL COMFORT
• Large-Print Rank & Suit Corners: High-contrast numbers and suit icons designed to stay crisp at a glance.
• Adjustable Card Size: Choose your preferred card scale right in Settings.
• Optional 4-Color Deck: Blue diamonds and green clubs help prevent suit mix-ups.
• Warm Table & Card Styles: Pick from calming felt colors and illustrated court cards (Heritage, Botanical, Art Deco, Maritime).
• Left-Handed Layout: Flip the draw pile to the right side whenever you prefer.

CLASSIC KLONDIKE, PLAYED YOUR WAY
• Draw 1 or Draw 3 modes.
• Winnable Deals (guaranteed solvable hands) or Classic Random shuffle.
• Offline Daily Challenge: One solvable deal for every date on the calendar—no internet needed.
• Gentle Helper Tools: Easy Undo, helpful Hints, Auto-Complete when the board is solved, and Smart Rewind if a deal hits a dead end.
• Optional Timer: Turn the timer off for unhurried play, or turn it on when you want to track speed.

PURE, PRIVATE & OFFLINE
• No ads, no pop-up interruptions, and no sign-in required.
• Works 100% offline—at home, on a flight, or anywhere you want a quiet moment.`
  },

  'ko-KR': {
    title: 'BigType Solitaire',
    shortDescription:
      '크고 선명한 글씨의 클래식 솔리테어! 광고 없이 오프라인으로 즐기는 매일의 두뇌 휴식.',
    fullDescription: `BigType Solitaire는 눈이 편안한 큰 글씨와 큰 카드로 여유롭게 즐길 수 있는 클래식 클론다이크 솔리테어 게임입니다.

작은 카드 숫자 때문에 눈을 찡그리거나, 복잡한 메뉴와 갑작스러운 광고에 방해받지 않고 차분하게 카드 정리에 집중해 보세요.

눈이 편한 큰 글씨 디자인
• 크고 또렷한 숫자·무늬: 한눈에 들어오는 고대비 대형 인덱스
• 카드 크기 조절: 설정에서 내 눈에 편한 카드 크기 선택 가능
• 4색 덱 지원: 파란 다이아몬드와 초록 클로버로 빨강·검정 혼동 방지
• 왼손잡이 모드: 드로우 덱 위치를 오른쪽으로 간편 전환
• 차분한 테이블 & 카드 테마: 눈부심이 적은 펠트 배경과 클래식 일러스트 카드

부담 없이 즐기는 클래식 솔리테어
• 1장 뽑기(Draw 1) & 3장 뽑기(Draw 3) 지원
• 풀 수 있는 패(Winnable) 모드와 클래식 랜덤 모드 선택 가능
• 오프라인 오늘의 도전(Daily Challenge): 인터넷 연결 없이 날짜별 도전 퍼즐 제공
• 든든한 편의 기능: 간편 되돌리기(Undo), 힌트(Hint), 자동 완성, 막혔을 때 되감기 지원
• 타이머 켜기/끄기: 시간 압박 없이 천천히 플레이 가능

광고 없는 100% 오프라인 플레이
• 로그인·회원가입 불필요, 개인정보 수집 없음
• 비행기 안이나 와이파이 없는 곳에서도 끊김 없이 쾌적하게 실행됩니다.`
  }
};

function getSelectedLocales() {
  const all = Object.keys(LISTINGS);
  if (!targetLocale) return all;
  if (!LISTINGS[targetLocale]) {
    throw new Error(`Unsupported locale '${targetLocale}'. Available: ${all.join(', ')}`);
  }
  return [targetLocale];
}

function validateCopy(locales) {
  for (const locale of locales) {
    const data = LISTINGS[locale];
    const tLen = data.title.length;
    const sLen = data.shortDescription.length;
    const fLen = data.fullDescription.length;
    console.log(`[${locale}] title=${tLen}/30, short=${sLen}/80, full=${fLen}/4000`);
    if (tLen > 30) throw new Error(`${locale} title exceeds 30 chars (${tLen})`);
    if (sLen > 80) throw new Error(`${locale} shortDescription exceeds 80 chars (${sLen})`);
    if (fLen > 4000) throw new Error(`${locale} fullDescription exceeds 4000 chars (${fLen})`);
  }
}

function resolveRequestedAssets() {
  const phoneScreenshots = PROMO_SCREENSHOT_FILES.map((name) =>
    path.join(PROMO_SCREENSHOTS_DIR, name)
  );
  const fullMap = {
    icon: [ICON_PATH],
    featureGraphic: [FEATURE_PATH],
    phoneScreenshots
  };

  let selected;
  if (textOnly) {
    selected = {};
  } else if (iconOnly) {
    selected = { icon: fullMap.icon };
  } else if (featureOnly) {
    selected = { featureGraphic: fullMap.featureGraphic };
  } else if (screenshotsOnly) {
    selected = { phoneScreenshots: fullMap.phoneScreenshots };
  } else {
    selected = fullMap;
  }

  for (const [imageType, files] of Object.entries(selected)) {
    for (const filePath of files) {
      if (!fs.existsSync(filePath)) {
        throw new Error(`Missing ${imageType} asset: ${filePath}`);
      }
    }
  }
  return selected;
}

async function run() {
  const { packageName } = readAppMetadata();
  const locales = getSelectedLocales();
  const selectedAssets = resolveRequestedAssets();

  console.log(`Target package: ${packageName}`);
  console.log('Validating Play Store listing copy & graphic assets...');
  validateCopy(locales);

  for (const [imageType, files] of Object.entries(selectedAssets)) {
    console.log(`   - ${imageType}: ${files.length} file(s) verified`);
  }

  if (dryRun) {
    console.log('\nDry run complete. No changes pushed to Google Play Console.');
    return;
  }

  const { keyFile, api } = createPlayPublisherClient();
  console.log(`Using service account key: ${keyFile}`);

  console.log('\nOpening Google Play Console Edit...');
  const editRes = await api.edits.insert({ packageName });
  const editId = editRes.data.id;
  console.log(`   - Edit ID: ${editId}`);

  const updateText = !iconOnly && !featureOnly && !screenshotsOnly;

  try {
    for (const locale of locales) {
      const copy = LISTINGS[locale];
      console.log(`\nUpdating [${locale}]...`);

      if (updateText) {
        await api.edits.listings.update({
          packageName,
          editId,
          language: locale,
          requestBody: {
            language: locale,
            title: copy.title,
            shortDescription: copy.shortDescription,
            fullDescription: copy.fullDescription
          }
        });
        console.log(`   - Listing text updated (${locale})`);
      }

      for (const [imageType, files] of Object.entries(selectedAssets)) {
        await api.edits.images.deleteall({
          packageName,
          editId,
          language: locale,
          imageType
        });
        for (const filePath of files) {
          await api.edits.images.upload({
            packageName,
            editId,
            language: locale,
            imageType,
            media: {
              mimeType: 'image/png',
              body: fs.createReadStream(filePath)
            }
          });
        }
        console.log(`   - Uploaded ${files.length} ${imageType} image(s) (${locale})`);
      }
    }

    console.log('\nValidating Edit...');
    await api.edits.validate({ packageName, editId });
    console.log('   - Validation passed');

    console.log('Committing Edit...');
    const commitRes = await commitEditSafely(api, packageName, editId, { sendForReview });
    console.log(`   - Committed (Commit ID: ${commitRes.data.id})`);
  } catch (err) {
    try {
      await api.edits.delete({ packageName, editId });
    } catch {}
    throw err;
  }

  // Read-back verification
  console.log('\nVerifying committed Play Store listings...');
  const verifyEdit = await api.edits.insert({ packageName });
  const verifyEditId = verifyEdit.data.id;
  try {
    const listingsRes = await api.edits.listings.list({ packageName, editId: verifyEditId });
    for (const listing of listingsRes.data.listings || []) {
      console.log(`\n=== [${listing.language}] ===`);
      console.log(`Title (${listing.title.length}): ${listing.title}`);
      console.log(`Short (${listing.shortDescription.length}): ${listing.shortDescription}`);
      console.log(`Full length: ${listing.fullDescription.length}`);
      for (const imageType of ['icon', 'featureGraphic', 'phoneScreenshots']) {
        const imgs = await api.edits.images.list({
          packageName,
          editId: verifyEditId,
          language: listing.language,
          imageType
        });
        console.log(`  - ${imageType}: ${(imgs.data.images || []).length}`);
      }
    }
  } finally {
    await api.edits.delete({ packageName, editId: verifyEditId });
  }
}

run().catch((err) => {
  console.error('\nFailed to update Play Store listing:');
  if (err.response?.data?.error) {
    console.error(JSON.stringify(err.response.data.error, null, 2));
  } else {
    console.error(err);
  }
  process.exit(1);
});

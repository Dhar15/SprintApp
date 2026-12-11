# Sprint — Swipe-Based Daily Learning App

> Replace mindless scrolling with intelligent, addictive micro-learning.  
> Live dictionary definitions. Real news. AI-generated quizzes. Zero friction.

---

## Screenshots

| Home Screen | Word Sprint | News Sprint |
|---|---|---|
| ![Home](assets/screenshots/main.png) | ![Word Sprint](assets/screenshots/word_sprint.png) | ![News Sprint](assets/screenshots/news_sprint.png) | 

| Word Quiz | Streak Calendar | Settings Page |
|---|---|---|
| ![Word Quiz](assets/screenshots/word_quiz.png) | ![Streak](assets/screenshots/streak.png) | ![Settings](assets/screenshots/settings.png) | 

---

## What is this?

Sprint is an Android app built with Flutter that gives you two focused learning modes designed for 5–15 minute morning sessions:

- **Word Sprint** — learn GRE/SAT words per session (configurable) with live dictionary definitions, phonetics, part of speech, and an MCQ quiz at the end
- **News Sprint** — read real news articles fetched fresh daily, then take an AI-generated comprehension quiz based on the actual content
- **Word of the Day** — a daily word from my personal Google Sheets vocabulary collection, shown on the home screen every morning with meaning and example. Cached for the day once fetched.
- **GK of the Day** — a daily General Knowledge fact from my personal curated collection, shown on the home screen with category context. Date-specific facts (e.g. national days) appear on their own date; every other day is a random pick. Served from Supabase with a bundled local fallback.

No login. No onboarding. Opens straight to the point.

---

## Prerequisites

- Flutter SDK 3.41+
- Android Studio (for Android SDK)
- Java 17
- A Groq API key (free) — for AI quiz generation
- A NewsAPI key (free) — for live news
- A Google account — for the Word of the Day API (Google Sheets + Apps Script, free)
- A Supabase account (free) — for GK of the Day REST API

---

## Installing Flutter

### Windows
```powershell
winget install Google.Flutter
# Restart terminal, then verify:
flutter --version
```

### macOS
```bash
brew install --cask flutter
flutter --version
```

### Linux
```bash
sudo snap install flutter --classic
flutter --version
```

---

## Android Setup

1. Download and install **Android Studio** from https://developer.android.com/studio
2. Open Android Studio and complete the setup wizard (downloads the Android SDK)
3. Go to **Settings → Languages & Frameworks → Android SDK → SDK Tools tab**
4. Check **Android SDK Command-line Tools (latest)** → Apply
5. Set your environment variables:

```powershell
# Windows PowerShell
[System.Environment]::SetEnvironmentVariable("ANDROID_HOME", "$env:LOCALAPPDATA\Android\Sdk", "User")
$current = [System.Environment]::GetEnvironmentVariable("PATH", "User")
[System.Environment]::SetEnvironmentVariable("PATH", "$current;$env:LOCALAPPDATA\Android\Sdk\platform-tools", "User")
```

6. Restart terminal, then accept licenses:
```powershell
flutter doctor --android-licenses
```

7. Verify:
```powershell
flutter doctor
```

---

## API Keys

Create `lib/core/utils/app_config.dart`:

```dart
class AppConfig {
  static const String groqModel       = 'openai/gpt-oss-120b';
  static const String groqApiKey      = 'Bearer gsk_your_key_here';
  static const String newsApiKey      = 'your_newsapi_key_here';
  static const String wordOfDayApiUrl = 'https://script.google.com/macros/s/YOUR_SCRIPT_ID/exec';
  static const String supabaseUrl     = 'https://YOUR_PROJECT.supabase.co';
  static const String supabaseAnonKey = 'your_supabase_anon_key';
}
```

This file is gitignored — never commit it.

**Groq** (AI quiz generation — free, no credit card needed):  
https://console.groq.com → API Keys → Create key
Groq retires models from time to time. If every quiz question becomes the generic "main topic" question and the log shows `model_not_found`, change `groqModel`.

**Supabase** (GK of the Day REST API — free tier):  
https://supabase.com → New project → copy Project URL and anon key

---

## Running the App

```powershell
# Install dependencies
flutter pub get

# Connect Android phone via USB
# Enable USB Debugging: Settings → About Phone → tap Build Number 7 times
# Settings → Developer Options → USB Debugging → On

# Verify Flutter sees your device
flutter devices

# Run on your phone
flutter run -d <your-device-id>
```

### Daily development workflow
Once `flutter run` is active:
```
r   → hot reload (UI changes, under 1 second)
R   → hot restart (logic/state changes, ~3 seconds)
q   → quit
```

Full rebuild only needed when adding packages or changing `AndroidManifest.xml`.

---

## Building a Release APK

```powershell
flutter build apk --release
# Output: build\app\outputs\flutter-apk\app-release.apk

# Install directly to connected phone:
flutter install
```

---

## Architecture

```
sprint_app/
├── lib/
│   ├── main.dart
│   ├── core/
│   │   ├── theme/app_theme.dart               ← Colors, fonts (DM Sans), design tokens
│   │   └── utils/
│   │       ├── storage_service.dart            ← SharedPreferences: word cache, stats, streak, settings
│   |       ├── notification_service.dart       ← Push Notifications to the user
│   |       ├── background_service.dart         ← Workmanager background (auto update widgets data in background)
│   |       └── app_config.dart                 ← API keys (gitignored)
|   |
│   │
│   └── features/
│       ├── home/
│       │   ├── screens/home_screen.dart          ← Home: greeting, streak chip, stats, sprint buttons
│       │   └── widgets/streak_calendar.dart      ← Bottom sheet: 3-month scrollable calendar
│       │
│       ├── settings/
│       │   └── settings_screen.dart              ← Word count, quiz count sliders + news topic picker
│       │
│       ├── word_sprint/
│       │   ├── models/word_model.dart            ← WordModel + fromDictionaryApi factory
│       │   ├── services/
│       │   │   ├── word_sprint_service.dart      ← Parallel API fetch, session logic, quiz gen
│       │   │   └── word_sprint_provider.dart     ← State machine (idle→loading→words→quiz→summary)
│       │   ├── screens/word_sprint_screen.dart
│       │   └── widgets/
│       │       ├── word_card.dart                ← Word, phonetic, POS, meaning, example
│       │       └── quiz_card.dart                ← MCQ with instant feedback
│       │
│       │── news_sprint/
│       │    ├── models/news_model.dart
│       │    ├── services/
│       │    │   ├── news_sprint_service.dart      ← NewsAPI fetch, topic filtering, Groq quiz gen
│       │    │   └── news_sprint_provider.dart     ← State machine
│       │    ├── screens/news_sprint_screen.dart
│       │    └── widgets/
│       │        ├── news_card.dart                ← Article card with Read More link
│       │        └── news_quiz_card.dart           ← AI-generated MCQ with explanation
│       │ 
│       ├── word_of_day/
│       │   ├── models/word_of_day_model.dart      ← WordOfDayModel
│       │   ├── services/word_of_day_service.dart  ← Fetch, day cache, widget push
│       │   └── widgets/word_of_day_card.dart      ← Expandable card on home screen
|       |
│       ├── gk_card/
│       │   ├── models/gk_fact_model.dart          ← GkFactModel
│       │   ├── services/gk_service.dart           ← Supabase GET/PATCH, date-aware daily pick, widget push, local JSON fallback
│       │   └── widgets/gk_card.dart               ← Expandable GK card, long-press edit sheet with category dropdown
│
└── assets/data/
    ├── word_list.json                             ← 315 GRE/SAT word strings (No definitions)
    └── gk_facts.json                              ← GK facts fallback (used when Supabase is unreachable)
```

---

## APIs

### Word Sprint — Free Dictionary API
- **Endpoint:** `https://api.dictionaryapi.dev/api/v2/entries/en/{word}`
- **Auth:** None. Completely free, no key needed.
- **Returns:** Definition, part of speech, phonetic pronunciation, usage examples
- **Caching:** Cached to SharedPreferences on first fetch. Works fully offline after that.

### News Sprint — NewsAPI
- **Endpoint:** `https://newsapi.org/v2/everything?language=en&sortBy=publishedAt`
- **Auth:** Free API key from newsapi.org
- **Cache:** Date-based — fetches once per day, serves from cache for the rest of the day
- **Topic filtering:** User-selectable from Settings (Technology, Business, Science, Health, Sports, Entertainment, Politics, or All)
- **Fallback:** 8 built-in static articles if network fails

### News Quiz — Groq (openai/gpt-oss-120b)
- **Endpoint:** `https://api.groq.com/openai/v1/chat/completions`
- **Auth:** Free API key from console.groq.com
- **Model:** set via `AppConfig.groqModel` (replaced `llama-3.3-70b-versatile`, which Groq retired)
- **What it does:** Reads each article and generates a comprehension question with 4 plausible options and an explanation. The prompt requires a question about a specific detail (figure, name, cause, consequence) that can't be answered from the headline alone
- **Free tier:** Rate limits vary by model — see console.groq.com for current limits

### Word of the Day — Google Sheets + Apps Script
- **Endpoint:** `https://script.google.com/macros/s/YOUR_ID/exec?action=word_of_day`
- **Auth:** None. Deployed as public Google Apps Script web app.
- **Returns:** Word, meaning, example sentence, difficulty
- **Cache:** Day-based — same word all day, refreshes at midnight
- **Offline:** Today's word is cached once fetched. With no cache and no connection, the card is hidden
- **Setup:** Paste your vocabulary into a Google Sheet (columns: word, meaning, example, difficulty) → Extensions → Apps Script → deploy as web app

### GK of the Day — Supabase REST API
- **Endpoint:** `https://YOUR_PROJECT.supabase.co/rest/v1/gk_facts?select=id,category,fact&active=eq.true&order=id.asc`
- **Auth:** Supabase anon key (public read). Service role key for writes — never put in app.
- **Returns:** Array of GK facts with id, category, and fact fields
- **Categories:** positions, history, science, sports, organisations, schemes, dates, currency, indexes, discoverers, geography, politics, authors, miscellaneous
- **Selection:** A `dates` fact that starts with a calendar date (e.g. "July 22 - National Flag Day") is shown only on that date. Otherwise a random fact from the rest of the pool, seeded by today's date so the app, widget and background task always agree
- **Cache:** Day-based — same fact all day
- **Fallback:** Local `gk_facts.json` asset if Supabase is unreachable
- **Widget:** Pushes to Android home screen GK of the Day widget via home_widget package
- **Edit:** Long press (mobile) or right-click (desktop) the GK card to edit any fact or its category directly from the app — sends a PATCH to Supabase

---

## How Word Sprint Works

```
Session start
  │
  ├─ Load word_list.json (315 strings) — instant, local
  ├─ Select N words (user-configured): 70% unseen + 30% review
  │   └─ If not enough reviewed words, backfills with new words
  │
  ├─ Fetch all definitions in parallel:
  │     ├─ Cached in SharedPreferences? → return instantly (0ms)
  │     └─ Not cached? → GET dictionaryapi.dev → parse → cache → return
  │
  ├─ Swipe through word cards (word, phonetic, POS, meaning, example)
  ├─ Auto-start MCQ quiz (question count user-configured)
  └─ Summary: words learned + accuracy %

From second session onwards: fully offline, all definitions cached.
```

## How News Sprint Works

```
Session start
  │
  ├─ Check date + topic cache → already fetched today for this topic? serve instantly
  ├─ Otherwise: GET newsapi.org with topic filter → summarize → cache for the day
  │
  ├─ Swipe through news cards (headline, summary, Read More link)
  │
  ├─ After last article → Groq generates quiz questions in parallel:
  │     For each article: send title + summary → receive question + 4 options + explanation
  │     (prompt asks about a specific detail, never something the headline answers)
  │
  └─ Summary: articles read + quiz score
```

## How Word of the Day Works

```
App open / Background task fires (daily, ~24hr interval)
  │
  ├─ Check day cache → already fetched today? show instantly (0ms)
  │
  ├─ Otherwise: GET Google Apps Script → pick word by day-of-year index
  │
  ├─ Cache as today's word → push to Word of the Day widget
  │
  └─ Show expandable card on home screen
        ├─ Collapsed: word + meaning (2 lines)
        └─ Expanded: full meaning + example sentence

Word rotates daily. Once fetched, today's word is cached; with no cache and no connection the card is hidden.
```

## Setting Up Word of the Day

1. Create a new Google Sheet with these columns:

   | A (word) | B (meaning) | C (example) | D (difficulty) |
   |----------|-------------|-------------|----------------|
   | Ephemeral | Lasting for a very short time | Fame is ephemeral in the age of social media | medium |

2. Paste all your words from your vocabulary document into this format

3. Go to **Extensions → Apps Script** in the sheet

4. Paste the Apps Script code (see `/scripts/word_of_day.gs` in this repo)

5. Click **Deploy → New deployment**:
   - Type: Web app
   - Execute as: Me
   - Who has access: Anyone

6. Copy the deployment URL and paste it into `app_config.dart` as `wordOfDayApiUrl`

7. Test in browser: `YOUR_URL?action=word_of_day` — should return JSON with a word
**Adding or editing words:** edit the Google Sheet directly. No redeploy is needed, but keep the header row and the tab name that matches `SHEET_NAME` in the script (default `Sheet1`). Today's word is cached, so edits show from the next day, and adding or removing rows shifts the upcoming rotation.

Available actions:
- `?action=word_of_day` — today's word (consistent all day)
- `?action=random` — random word from your collection
- `?action=all` — full word list as JSON

## How GK of the Day Works

```
App open / Background task fires
  │
  ├─ Check day cache → already picked today? serve instantly
  │
  ├─ Otherwise: GET Supabase gk_facts table (active facts, ordered by id)
  │     └─ If Supabase unreachable → fall back to local gk_facts.json asset
  │
  ├─ Pick today's fact:
  │     ├─ A `dates` fact starting with today's date (e.g. "July 22 - ...")? → show it
  │     └─ Otherwise → random fact from the general pool (date-keyed facts for
  │           other days excluded), seeded by today's date so the app, widget
  │           and background task all agree
  │
  ├─ Cache today's index to SharedPreferences
  │
  ├─ Push fact + category to GK of the Day widget
  │
  └─ Show expandable card on home screen
        ├─ Collapsed: fact text (2 lines) + category chip + "Hold to edit" hint
        └─ Expanded: full fact text

To edit a fact: long press the card (mobile) or right-click (desktop)
→ edit the fact text and/or change the category from a dropdown
→ tap Save → PATCH sent to Supabase → card updates immediately
```

## Setting Up GK of the Day

1. Create a Supabase project at https://supabase.com

2. Run this in the SQL Editor to create the table:

```sql
create table gk_facts (
  id serial primary key,
  category text not null,
  fact text not null,
  active boolean default true,
  created_at timestamptz default now()
);

alter table gk_facts enable row level security;

create policy "Public read"
  on gk_facts for select
  using (true);
```

3. Import your facts via the Supabase Table Editor (CSV import) or SQL insert
**Date-specific facts:** for a `dates` fact to appear only on its own day, start the text with the date, e.g. `July 22 - National Flag Day ...`. Full or abbreviated month names work ("Sep 5", "22 July"). A `dates` fact that doesn't start with a date is treated as a normal fact.

4. Copy your **Project URL** and **anon key** from Project Settings → API and add them to `app_config.dart`

5. To update a fact from the app: long press the GK card → edit → Save

6. To update a fact directly via curl:

```bash
curl -X PATCH "https://YOUR_PROJECT.supabase.co/rest/v1/gk_facts?id=eq.FACT_ID" \
  -H "apikey: YOUR_SERVICE_ROLE_KEY" \
  -H "Authorization: Bearer YOUR_SERVICE_ROLE_KEY" \
  -H "Content-Type: application/json" \
  -d '{"fact": "Updated fact text", "category": "history"}'
```

Note: use **service role key** for curl/Postman writes (never put this in the app). The app uses the **anon key** for both reads and its own PATCH calls, which works because the facts are my personal data.

---

## Settings

Accessible via the tune icon (⚙) on the home screen top bar.

| Setting | Default | Range |
|---------|---------|-------|
| Words per session | 12 | 5 – 20 |
| Quiz questions | 8 | 3 – words per session |
| News topic | All | All, Technology, Business, Science, Health, Sports, Entertainment, Politics |
| Daily Reminder | Off | Toggle ON and configure clock timing as per your preference |
| Widget Refresh | 09:00 AM | Configure clock timing as per your preference |

Quiz questions auto-clamp when words per session is reduced below the current quiz count.  
News cache invalidates automatically when topic is changed.

---

## Streak & Calendar

Tap the streak chip (🔥 Day N) on the home screen to open a 3-month scrollable calendar. Days you completed a Word Sprint or News Sprint session are marked with 🔥. Today is marked with ⭕. Streak resets if you miss a day.

---

## Push Notifications

Get notifications as per your convenience - enable them from settings and set a fixed time you'd like the reminder to be sent so you never miss out on your streaks.

---

## Home Screen Widgets

### Word of the Day Widget
Add to your home screen to see today's vocabulary word without opening the app. Shows the word and its meaning. Tapping opens Sprint.

### GK of the Day Widget
Add to your home screen to see today's GK fact without opening the app. Shows the fact and its category. Tapping opens Sprint.

Both widgets auto-refresh daily via a background task (Workmanager). For reliable background updates on your device go to:
**Settings → Apps → Sprint → Battery → Unrestricted**

## Troubleshooting

| Problem | Fix |
|---------|-----|
| `flutter: command not found` | Add Flutter `bin/` to PATH, restart terminal |
| `ANDROID_HOME not found` | Set env var pointing to SDK folder, restart terminal |
| `cmdline-tools component is missing` | Android Studio → SDK Manager → SDK Tools → install Command-line Tools |
| `Unsupported class file major version 65` | Update `gradle-wrapper.properties` to Gradle 8.11.1 |
| `Unknown Kotlin JVM target: 21` | Set `jvmTarget = "17"` in `android/app/build.gradle` |
| `AGP requires 8.9.1 or higher` | Set AGP to `8.9.1` in `settings.gradle`, Gradle to `8.11.1` in wrapper |
| `ic_launcher not found` | Run `flutter create . --platforms=android` to regenerate icons |
| Read More links not opening | Add `https` scheme to `<queries>` block in `AndroidManifest.xml` |
| Words show "No definition available" | Check internet. After first fetch cached and works offline. |
| News not loading | Check NewsAPI key in `app_config.dart`. Falls back to static articles if invalid. |
| Seeing old/wrong news after topic change | Add `clearNewsCache()` call once in provider, hot restart, then remove it |
| Quiz shows fallback questions | Check the Groq key has the `Bearer ` prefix. If the log shows `model_not_found`, Groq retired the model — update `groqModel` in `app_config.dart`. Look for `[NewsQuiz]` log lines: they show HTTP status, timing and `finish_reason` |
| Fonts look wrong on first run | DM Sans downloads via google_fonts on first launch — needs internet once |
| GK of the day update fails | Confirm Row Level Security policy allows updates, or use service role key for direct curl edits |

---

## Roadmap

| Feature | Status |
|---------|--------|
| Home screen, Word Sprint, News Sprint | Done |
| Live definitions via Free Dictionary API | Done |
| Phonetic pronunciation + part of speech | Done |
| Word definition cache (offline after first use) | Done |
| NewsAPI integration (fresh daily news) | Done |
| AI quiz generation via Groq (openai/gpt-oss-120b) | Done |
| Date + topic based news cache | Done |
| Streak tracking (consecutive days) | Done |
| Streak calendar (3-month scrollable view) | Done |
| Read More links to full articles | Done |
| Settings: word count, quiz count, news topic | Done |
| Push notification daily reminder | Done |
| Word of the Day from personal collection (Google Sheet API) | Done |
| Word of the Day home screen widget | Done |
| GK of the Day home screen widget | Done |
| GK of the Day — Supabase REST API (GET + PATCH)      | Done |
| In-app GK fact editing (long press → edit sheet)     | Done |
| Daily background widget refresh (Workmanager)        | Done |
| Widget refresh time configurable from Settings       | Done |
| Weekly progress report notification | Planned |
| iOS support | Planned |

---

*Flutter 3.41 · Android 5.0+ · No login · No ads · Let's sprint!*
import { callCard, charityCareLetter, disputeProviderLetter, itemizedBillLetter } from "@marshal/analyze";
import { loadDemoLibrary } from "@marshal/fixtures";
import { formatCents, Library, MemoryStore, type AnalysisRun, type CaseView, type Finding, type Protection } from "@marshal/records";
import { StatusBar } from "expo-status-bar";
import { useEffect, useState } from "react";
import { Image, Pressable, ScrollView, Text, useWindowDimensions, View } from "react-native";
import { downloadText, takePhoto, type Photo } from "./src/files";
import { latestPhoto, loadLibrary, saveLibrary } from "./src/persist";
import { styles, theme } from "./src/theme";

const PHOTO_LETTER = `Hello,

Please send me an itemized bill for this care. List every charge on its own line, with the date, the code, the units, and the amount.

Account number:
Dates of service:

I will add my name and address before I send this.

Thank you.`;

type LetterPage = { title: string; body: string; filename: string; note: string };

type BillPages = { caseId: string; documentId: string; pageCount: number; photoUrl: string };

type Place =
  | { name: "capture" }
  | { name: "preview"; photo: Photo; append?: BillPages }
  | ({ name: "saved" } & BillPages)
  | { name: "saved"; photoUrl: string }
  | { name: "results"; library: Library; caseId: string };

type Screen = Place | { name: "letter"; pages: LetterPage[]; returnTo: Place };

export default function App() {
  const { width, height } = useWindowDimensions();
  const framed = width >= 520 && height >= 760;
  const [screen, setScreen] = useState<Screen>({ name: "capture" });
  const [error, setError] = useState<string | undefined>();
  const dark = screen.name === "capture" || screen.name === "preview";

  async function shoot() {
    setError(undefined);
    const photo = await takePhoto();
    if (photo) setScreen({ name: "preview", photo });
  }

  async function keep(photo: Photo, append?: BillPages) {
    const library = (await loadLibrary()) ?? (await Library.create(new MemoryStore()));
    if (append) {
      await library.addPage({
        caseId: append.caseId,
        documentId: append.documentId,
        filename: photo.name,
        mime: photo.mime,
        bytes: photo.bytes,
      });
      await saveLibrary(library);
      setScreen({
        name: "saved",
        caseId: append.caseId,
        documentId: append.documentId,
        pageCount: append.pageCount + 1,
        photoUrl: photo.previewUrl,
      });
      return;
    }
    const { caseId, document } = await library.addDocument({
      kind: "unknown",
      filename: photo.name,
      mime: photo.mime,
      bytes: photo.bytes,
    });
    await saveLibrary(library);
    setScreen({ name: "saved", photoUrl: photo.previewUrl, caseId, documentId: document.id, pageCount: 1 });
  }

  async function openSample() {
    setError(undefined);
    const library = await loadDemoLibrary();
    const caseId = (await library.listCaseIds())[0];
    if (!caseId) throw new Error("The sample bill did not open.");
    setScreen({ name: "results", library, caseId });
  }

  return (
    <View style={styles.desk}>
      <StatusBar style={dark ? "light" : "dark"} />
      <View style={[styles.phone, framed ? styles.phoneFrame : null, { backgroundColor: dark ? theme.desk : theme.paper }]}>
        {error ? <Text style={styles.fine}>{error}</Text> : null}
        {screen.name === "capture" ? (
          <Capture
            onShoot={() => void shoot().catch((reason: Error) => setError(reason.message))}
            onSample={() => void openSample().catch((reason: Error) => setError(reason.message))}
            onSaved={(photoUrl) => setScreen({ name: "saved", photoUrl })}
          />
        ) : null}
        {screen.name === "preview" ? (
          <Preview
            photo={screen.photo}
            onRetake={() => setScreen(screen.append ? { name: "saved", ...screen.append } : { name: "capture" })}
            onUse={() => void keep(screen.photo, screen.append).catch((reason: Error) => setError(reason.message))}
          />
        ) : null}
        {screen.name === "saved" ? (
          <Saved
            photoUrl={screen.photoUrl}
            pageCount={"pageCount" in screen ? screen.pageCount : 1}
            canAdd={"documentId" in screen}
            onAdd={
              "documentId" in screen
                ? () =>
                    void takePhoto()
                      .then((photo) => {
                        if (!photo || !("documentId" in screen)) return;
                        setScreen({ name: "preview", photo, append: screen });
                      })
                      .catch((reason: Error) => setError(reason.message))
                : undefined
            }
            onLetter={() =>
              setScreen({
                name: "letter",
                pages: [{ title: "Itemized bill", body: PHOTO_LETTER, filename: "itemized-bill.txt", note: "Add your name before you send it. You decide." }],
                returnTo: screen,
              })
            }
            onHome={() => setScreen({ name: "capture" })}
          />
        ) : null}
        {screen.name === "results" ? (
          <Results
            library={screen.library}
            caseId={screen.caseId}
            onHome={() => setScreen({ name: "capture" })}
            onLetter={(pages) => setScreen({ name: "letter", pages, returnTo: screen.name === "results" ? screen : { name: "capture" } })}
          />
        ) : null}
        {screen.name === "letter" ? <Letter pages={screen.pages} onBack={() => setScreen(screen.returnTo)} /> : null}
      </View>
    </View>
  );
}

function Capture({ onShoot, onSample, onSaved }: { onShoot: () => void; onSample: () => void; onSaved: (url: string) => void }) {
  const [lastUrl, setLastUrl] = useState<string | undefined>();
  useEffect(() => {
    let alive = true;
    void latestPhoto().then((photo) => {
      if (alive && photo) setLastUrl(photo.url);
    });
    return () => {
      alive = false;
    };
  }, []);

  return (
    <View style={styles.dark}>
      <Text style={styles.wordmark}>MARSHAL</Text>
      <Text style={styles.hero}>Photograph{"\n"}your bill.</Text>
      <Text style={styles.lede}>One page at a time. It stays on this phone.</Text>
      <View style={styles.grow} />
      <Pressable accessibilityRole="button" accessibilityLabel="Take photo" onPress={onShoot} style={styles.shutter}>
        <CameraGlyph />
      </Pressable>
      <Text style={styles.shutterLabel}>Take photo</Text>
      <Pressable accessibilityRole="button" onPress={onSample}>
        <Text style={styles.ghost}>See a sample</Text>
      </Pressable>
      {lastUrl ? (
        <Pressable accessibilityRole="button" onPress={() => onSaved(lastUrl)}>
          <Text style={styles.ghost}>Your last photo</Text>
        </Pressable>
      ) : null}
      <Text style={styles.fine}>Educational. Not legal, medical, or financial advice.</Text>
    </View>
  );
}

function Preview({ photo, onUse, onRetake }: { photo: Photo; onUse: () => void; onRetake: () => void }) {
  return (
    <View style={styles.fill}>
      <Image source={{ uri: photo.previewUrl }} style={styles.fill} resizeMode="cover" />
      <View style={styles.previewBar}>
        <Pressable accessibilityRole="button" onPress={onUse} style={styles.limeButton}>
          <Text style={styles.limeText}>Use this photo</Text>
        </Pressable>
        <Pressable accessibilityRole="button" onPress={onRetake} style={styles.outline}>
          <Text style={styles.outlineText}>Retake</Text>
        </Pressable>
      </View>
    </View>
  );
}

function Saved({
  photoUrl,
  pageCount,
  canAdd,
  onAdd,
  onLetter,
  onHome,
}: {
  photoUrl: string;
  pageCount: number;
  canAdd: boolean;
  onAdd?: () => void;
  onLetter: () => void;
  onHome: () => void;
}) {
  const title = pageCount === 1 ? "Page 1 is on this phone." : `${pageCount} pages are on this phone.`;
  return (
    <View style={styles.light}>
      <View style={styles.topBar}>
        <Pressable accessibilityRole="button" onPress={onHome}>
          <Text style={styles.back}>Back</Text>
        </Pressable>
      </View>
      <ScrollView contentContainerStyle={styles.scroll}>
        <Image source={{ uri: photoUrl }} style={styles.thumb} resizeMode="cover" />
        <Text style={styles.savedTitle}>{title}</Text>
        <Text style={styles.copy}>
          {canAdd
            ? "A hospital bill is usually a stack. Add the next page, including the itemized charges. Stop when the whole bill is here."
            : "This photo is still on this phone."}
        </Text>
      </ScrollView>
      <View style={styles.dock}>
        {canAdd && onAdd ? (
          <Pressable accessibilityRole="button" onPress={onAdd} style={styles.primary}>
            <Text style={styles.primaryText}>Add another page</Text>
          </Pressable>
        ) : null}
        <Pressable accessibilityRole="button" onPress={onLetter} style={canAdd ? styles.quiet : styles.primary}>
          <Text style={canAdd ? styles.quietText : styles.primaryText}>That&apos;s the whole bill</Text>
        </Pressable>
      </View>
    </View>
  );
}

function Results({
  library,
  caseId,
  onHome,
  onLetter,
}: {
  library: Library;
  caseId: string;
  onHome: () => void;
  onLetter: (pages: LetterPage[]) => void;
}) {
  const [view, setView] = useState<CaseView | undefined>();
  useEffect(() => {
    let alive = true;
    void library.project(caseId).then((next) => {
      if (alive) setView(next);
    });
    return () => {
      alive = false;
    };
  }, [library, caseId]);

  const run = view?.runs.at(-1);
  if (!view || !run) {
    return (
      <View style={styles.light}>
        <Text style={styles.lede}>Reading the bill…</Text>
      </View>
    );
  }

  const pages = letterPages(view);
  return (
    <View style={styles.light}>
      <View style={styles.topBar}>
        <Pressable accessibilityRole="button" onPress={onHome}>
          <Text style={styles.back}>Back</Text>
        </Pressable>
        <Text style={styles.who}>{view.episode.providerName ?? "Your bill"}</Text>
        <Text style={styles.pill}>Sample</Text>
      </View>
      <ScrollView contentContainerStyle={styles.scroll}>
        <Text style={styles.figure}>{formatCents(run.summary.possibleErrorCents)}</Text>
        <Text style={styles.figureLabel}>might be a billing mistake.</Text>
        <View style={styles.stats}>
          <View style={styles.stat}>
            <Text style={styles.statValue}>{shown(run.summary.billedCents)}</Text>
            <Text style={styles.statLabel}>Billed</Text>
          </View>
          <View style={styles.stat}>
            <Text style={styles.statValue}>{shown(run.summary.amountDueCents)}</Text>
            <Text style={styles.statLabel}>This paper says you owe</Text>
          </View>
        </View>
        {run.findings.map((finding) => (
          <Card key={finding.id} finding={finding} />
        ))}
        {run.protections.filter(showProtection).map((protection) => (
          <ProtectionCard key={protection.id} protection={protection} />
        ))}
        <Text style={styles.note}>
          The price comparison uses a sample file, not Medicare. This is educational. It is not legal, medical, or financial advice.
        </Text>
      </ScrollView>
      {pages.length > 0 ? (
        <View style={styles.dock}>
          <Pressable accessibilityRole="button" onPress={() => onLetter(pages)} style={styles.primary}>
            <Text style={styles.primaryText}>{pages.length > 1 ? "See the letters" : "See the letter"}</Text>
          </Pressable>
        </View>
      ) : null}
    </View>
  );
}

function Letter({ pages, onBack }: { pages: LetterPage[]; onBack: () => void }) {
  const [index, setIndex] = useState(0);
  const page = pages[index] ?? pages[0];
  if (!page) return null;
  return (
    <View style={styles.light}>
      <View style={styles.topBar}>
        <Pressable accessibilityRole="button" onPress={onBack}>
          <Text style={styles.back}>Back</Text>
        </Pressable>
        <Text style={styles.who}>{page.title}</Text>
        <View />
      </View>
      {pages.length > 1 ? (
        <View style={styles.choiceRow}>
          {pages.map((item, itemIndex) => (
            <Pressable key={item.filename} accessibilityRole="button" onPress={() => setIndex(itemIndex)} style={[styles.choice, itemIndex === index ? styles.choiceOn : null]}>
              <Text style={[styles.choiceText, itemIndex === index ? styles.choiceTextOn : null]}>{item.title}</Text>
            </Pressable>
          ))}
        </View>
      ) : null}
      <ScrollView contentContainerStyle={styles.scroll}>
        <View style={styles.letterCard}>
          <Text style={styles.letterText}>{page.body}</Text>
        </View>
        <Text style={styles.note}>{page.note}</Text>
      </ScrollView>
      <View style={styles.dock}>
        <Pressable accessibilityRole="button" onPress={() => downloadText(page.filename, page.body, "text/plain")} style={styles.primary}>
          <Text style={styles.primaryText}>Download letter</Text>
        </Pressable>
      </View>
    </View>
  );
}

function Card({ finding }: { finding: Finding }) {
  const hot = finding.severity === "likely_error";
  return (
    <View style={[styles.card, { backgroundColor: hot ? theme.hotWash : theme.warmWash }]}>
      <Text style={[styles.kicker, { color: hot ? theme.hot : "#8a5a00" }]}>{hot ? "Likely a mistake" : "Worth a question"}</Text>
      <Text style={styles.cardTitle}>{finding.title}</Text>
      <Text style={styles.cardBody}>{finding.explanation}</Text>
    </View>
  );
}

function ProtectionCard({ protection }: { protection: Protection }) {
  const good = protection.applies === "yes";
  return (
    <View style={[styles.card, { backgroundColor: good ? theme.goodWash : theme.quietWash }]}>
      <Text style={[styles.kicker, { color: good ? theme.good : theme.muted }]}>{good ? "Might wipe out the balance" : "Maybe"}</Text>
      <Text style={styles.cardTitle}>{protection.title}</Text>
      <Text style={styles.cardBody}>{good ? shortCharity(protection) : protection.explanation}</Text>
    </View>
  );
}

function CameraGlyph() {
  return (
    <View style={{ width: 36, height: 28, borderRadius: 6, borderWidth: 3, borderColor: theme.ink, alignItems: "center", justifyContent: "center" }}>
      <View style={{ width: 12, height: 12, borderRadius: 6, borderWidth: 3, borderColor: theme.ink }} />
    </View>
  );
}

function letterPages(view: CaseView): LetterPage[] {
  const today = new Date().toISOString();
  const pages: LetterPage[] = [];
  const dispute = disputeProviderLetter(view, today);
  const card = callCard(view, today);
  const itemized = itemizedBillLetter(view, today);
  const charity = charityCareLetter(view, today);
  const kinds = new Set(view.runs.at(-1)?.findings.flatMap((finding) => finding.supportsActions) ?? []);
  const send = "Add your name before you send it. You decide.";
  if (dispute.body) pages.push({ title: "The charge", body: dispute.body, filename: "question-a-charge.txt", note: send });
  if (card.body) pages.push({ title: "Call card", body: card.body, filename: "call-card.txt", note: "Keep this if you call. You decide what to say." });
  if (itemized.body && (kinds.has("request_itemized_bill") || view.lines.length === 0)) {
    pages.push({ title: "Itemized bill", body: itemized.body, filename: "itemized-bill.txt", note: send });
  }
  if (charity.body) pages.push({ title: "Charity care", body: charity.body, filename: "charity-care.txt", note: send });
  return pages;
}

function showProtection(protection: Protection): boolean {
  if (protection.applies === "no") return false;
  return protection.id === "wa-charity-care" || protection.id === "nsa-balance-billing";
}

function shortCharity(protection: Protection): string {
  const amount = protection.estimatedDiscountCents !== undefined ? ` About ${formatCents(protection.estimatedDiscountCents)} of what this paper says you owe.` : "";
  return `Washington may require a write-off of what you owe the hospital.${amount} You still apply. The hospital checks your income. This sample uses a made-up hospital, not the state list.`;
}

function shown(cents: number | undefined): string {
  return cents === undefined ? "—" : formatCents(cents);
}

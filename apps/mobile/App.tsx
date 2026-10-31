import { analyzeCase, charityCareLetter, itemizedBillLetter, parseBillText, renderReport } from "@marshal/analyze";
import { demoAnalyzers, ingestTextBill, loadDemoLibrary } from "@marshal/fixtures";
import { importLibrary, Library, MemoryStore, type ArchiveBundle, type CareSetting, type CoverageKind, type FacilityKind, type NetworkStatus } from "@marshal/records";
import { StatusBar } from "expo-status-bar";
import { useEffect, useState } from "react";
import { Pressable, ScrollView, Text, TextInput, View } from "react-native";
import { downloadText, pickTextFile } from "./src/files";
import { styles } from "./src/theme";

const DISCLAIMER =
  "Marshal explains a bill and drafts a letter. It is not legal, medical, or financial advice. You decide what to send. The record stays on this device unless you download it.";

type Screen =
  | { name: "home" }
  | { name: "entry" }
  | { name: "report"; library: Library; caseId: string };

export default function App() {
  const [screen, setScreen] = useState<Screen>({ name: "home" });
  const [error, setError] = useState<string | undefined>();

  async function openSample() {
    setError(undefined);
    const library = await loadDemoLibrary();
    const caseId = (await library.listCaseIds())[0];
    if (!caseId) throw new Error("The sample case did not open.");
    setScreen({ name: "report", library, caseId });
  }

  async function openArchive() {
    setError(undefined);
    const file = await pickTextFile();
    if (!file) return;
    const bundle = JSON.parse(file.text) as ArchiveBundle;
    const passphrase = bundle.encryption === "none" ? undefined : windowPassphrase();
    if (bundle.encryption !== "none" && !passphrase) return;
    const library = await importLibrary(bundle, new MemoryStore(), passphrase);
    const caseId = (await library.listCaseIds())[0];
    if (!caseId) throw new Error("That archive has no case yet.");
    setScreen({ name: "report", library, caseId });
  }

  return (
    <View style={styles.page}>
      <StatusBar style="dark" />
      <ScrollView contentContainerStyle={styles.column}>
        {error ? <Text style={styles.error}>{error}</Text> : null}
        {screen.name === "home" ? (
          <Home
            onSample={() => void openSample().catch((reason: Error) => setError(reason.message))}
            onEntry={() => setScreen({ name: "entry" })}
            onOpen={() => void openArchive().catch((reason: Error) => setError(reason.message))}
          />
        ) : null}
        {screen.name === "entry" ? (
          <Entry
            onBack={() => setScreen({ name: "home" })}
            onDone={(library, caseId) => setScreen({ name: "report", library, caseId })}
          />
        ) : null}
        {screen.name === "report" ? (
          <Report library={screen.library} caseId={screen.caseId} onHome={() => setScreen({ name: "home" })} />
        ) : null}
      </ScrollView>
    </View>
  );
}

function Home({ onSample, onEntry, onOpen }: { onSample: () => void; onEntry: () => void; onOpen: () => void }) {
  return (
    <>
      <Text style={styles.title}>Marshal</Text>
      <Text style={styles.body}>{DISCLAIMER}</Text>
      <Text style={styles.body}>
        Start with a made-up hospital bill, or paste your own bill as text. A photo reader is not connected yet. The sample prices are not Medicare rates.
      </Text>
      <Button label="See a sample bill" onPress={onSample} />
      <Button label="Enter a bill" onPress={onEntry} secondary />
      <Button label="Open a saved archive" onPress={onOpen} secondary />
    </>
  );
}

function Entry({ onBack, onDone }: { onBack: () => void; onDone: (library: Library, caseId: string) => void }) {
  const [bill, setBill] = useState("");
  const [state, setState] = useState("WA");
  const [household, setHousehold] = useState("2");
  const [income, setIncome] = useState("");
  const [coverage, setCoverage] = useState<CoverageKind>("unknown");
  const [facilityKind, setFacilityKind] = useState<FacilityKind | "from-bill">("from-bill");
  const [careSetting, setCareSetting] = useState<CareSetting>("unknown");
  const [network, setNetwork] = useState<NetworkStatus>("unknown");
  const [error, setError] = useState<string | undefined>();

  async function run() {
    setError(undefined);
    const parsed = parseBillText(bill);
    const library = await Library.create(new MemoryStore());
    const householdSize = Number(household);
    const incomeDollars = income.trim() === "" ? undefined : Number(income);
    if (!Number.isInteger(householdSize) || householdSize < 1) throw new Error("Enter the number of people in the household.");
    if (incomeDollars !== undefined && !Number.isFinite(incomeDollars)) throw new Error("Enter income as dollars, such as 54100.");
    await library.setProfile({
      state: state.trim().toUpperCase(),
      householdSize,
      annualIncomeCents: incomeDollars === undefined ? undefined : Math.round(incomeDollars * 100),
      coverage,
    });
    const caseId = await ingestTextBill(library, bill);
    await library.updateEpisode(caseId, {
      ...parsed.episode,
      careSetting,
      network,
      facilityKind: facilityKind === "from-bill" ? parsed.episode.facilityKind : facilityKind,
    });
    await analyzeCase(library, caseId, demoAnalyzers(), new Date().toISOString());
    onDone(library, caseId);
  }

  return (
    <>
      <Text style={styles.title}>Your bill</Text>
      <Text style={styles.body}>Paste the simple text format. Amounts are cents. The original text is saved in the archive before the check runs.</Text>
      <Text style={styles.label}>Bill text</Text>
      <TextInput
        accessibilityLabel="Bill text"
        multiline
        style={[styles.input, styles.area]}
        value={bill}
        onChangeText={setBill}
        autoCorrect={false}
      />
      <Button
        label="Load a text file"
        secondary
        onPress={() => {
          void pickTextFile().then((file) => {
            if (file) setBill(file.text);
          });
        }}
      />
      <Field label="State" value={state} onChange={setState} />
      <Field label="People in the household" value={household} onChange={setHousehold} />
      <Field label="Household income in dollars, before taxes" value={income} onChange={setIncome} />
      <Choice
        label="Coverage"
        value={coverage}
        options={[
          ["unknown", "Not sure"],
          ["fully_insured", "Insurance plan"],
          ["self_funded", "Employer plan that pays its own claims"],
          ["self_pay", "Not using insurance"],
          ["uninsured", "No insurance"],
          ["medicare", "Medicare"],
          ["medicaid", "Medicaid"],
        ]}
        onChange={setCoverage}
      />
      <Choice
        label="Where the care happened"
        value={facilityKind}
        options={[
          ["from-bill", "Use the bill text"],
          ["hospital", "Hospital"],
          ["office", "Office"],
          ["unknown", "Not sure"],
        ]}
        onChange={setFacilityKind}
      />
      <Choice
        label="Kind of visit"
        value={careSetting}
        options={[
          ["unknown", "Not sure"],
          ["emergency", "Emergency"],
          ["scheduled", "Scheduled"],
          ["ground_ambulance", "Ground ambulance"],
        ]}
        onChange={setCareSetting}
      />
      <Choice
        label="Network"
        value={network}
        options={[
          ["unknown", "Not sure"],
          ["in", "In network"],
          ["out", "Out of network"],
        ]}
        onChange={setNetwork}
      />
      {error ? <Text style={styles.error}>{error}</Text> : null}
      <Button label="Check this bill" onPress={() => void run().catch((reason: Error) => setError(reason.message))} />
      <Button label="Back" secondary onPress={onBack} />
    </>
  );
}

function Report({ library, caseId, onHome }: { library: Library; caseId: string; onHome: () => void }) {
  const [report, setReport] = useState<string>("Reading the archive…");
  const [letters, setLetters] = useState<{ title: string; kind: "request_itemized_bill" | "request_charity_care"; body?: string; missing?: string }[]>([]);
  const [passphrase, setPassphrase] = useState("");
  const [notice, setNotice] = useState<string | undefined>();

  useEffect(() => {
    let alive = true;
    void library.project(caseId).then((view) => {
      if (!alive) return;
      const run = view.runs.at(-1);
      setReport(run ? renderReport(view, run) : "This case has no check yet.");
      const today = new Date().toISOString();
      const itemized = itemizedBillLetter(view, today);
      const charity = charityCareLetter(view, today);
      setLetters([
        { title: "Ask for an itemized bill", kind: "request_itemized_bill", body: itemized.body, missing: itemized.missingFacts.join(", ") },
        { title: "Ask about charity care", kind: "request_charity_care", body: charity.body, missing: charity.missingFacts.join(", ") },
      ]);
    });
    return () => {
      alive = false;
    };
  }, [library, caseId]);

  async function saveLetter(title: string, body: string, kind: "request_itemized_bill" | "request_charity_care") {
    const view = await library.project(caseId);
    const run = view.runs.at(-1);
    if (!run) throw new Error("Run the check before saving a letter.");
    const action = await library.saveAction(caseId, kind, run.id, body);
    await library.markActionExported(caseId, action.id);
    downloadText(`${kind}.txt`, body, "text/plain");
    setNotice(`${title} was saved in the archive and downloaded. Add your name before you send it.`);
  }

  async function saveArchive() {
    const bundle = await library.exportBundle(passphrase.trim() === "" ? undefined : passphrase.trim());
    downloadText("marshal-archive.json", JSON.stringify(bundle), "application/json");
    setNotice(passphrase.trim() === "" ? "Archive downloaded. It is not encrypted." : "Encrypted archive downloaded. Keep the passphrase. Marshal cannot recover it.");
  }

  return (
    <>
      <Text style={styles.title}>Your report</Text>
      <Text style={styles.report}>{report}</Text>
      {letters.map((letter) => (
        <View key={letter.title} style={styles.row}>
          <Text style={styles.label}>{letter.title}</Text>
          {letter.body ? (
            <>
              <Text style={styles.report}>{letter.body}</Text>
              <Button
                label={`Download “${letter.title}”`}
                onPress={() =>
                  void saveLetter(letter.title, letter.body ?? "", letter.kind).catch((reason: Error) => setNotice(reason.message))
                }
              />
            </>
          ) : (
            <Text style={styles.body}>This letter needs: {letter.missing}.</Text>
          )}
        </View>
      ))}
      <Field label="Passphrase for the download, optional" value={passphrase} onChange={setPassphrase} />
      <Button label="Download your archive" onPress={() => void saveArchive().catch((reason: Error) => setNotice(reason.message))} />
      {notice ? <Text style={styles.body}>{notice}</Text> : null}
      <Button label="Start over" secondary onPress={onHome} />
    </>
  );
}

function Field({ label, value, onChange }: { label: string; value: string; onChange: (value: string) => void }) {
  return (
    <>
      <Text style={styles.label}>{label}</Text>
      <TextInput accessibilityLabel={label} style={styles.input} value={value} onChangeText={onChange} autoCorrect={false} />
    </>
  );
}

function Choice<T extends string>({
  label,
  value,
  options,
  onChange,
}: {
  label: string;
  value: T;
  options: [T, string][];
  onChange: (value: T) => void;
}) {
  return (
    <View style={styles.row}>
      <Text style={styles.label}>{label}</Text>
      {options.map(([option, text]) => (
        <Button key={option} label={value === option ? `${text} (selected)` : text} secondary={value !== option} onPress={() => onChange(option)} />
      ))}
    </View>
  );
}

function Button({ label, onPress, secondary = false }: { label: string; onPress: () => void; secondary?: boolean }) {
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={label} onPress={onPress} style={[styles.button, secondary ? styles.secondary : null]}>
      <Text style={[styles.buttonText, secondary ? styles.secondaryText : null]}>{label}</Text>
    </Pressable>
  );
}

function windowPassphrase(): string | undefined {
  const prompt = (globalThis as { prompt?: (message: string) => string | null }).prompt;
  const value = prompt?.("Enter the archive passphrase.");
  return value?.trim() ? value.trim() : undefined;
}

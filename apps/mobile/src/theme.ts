import { Platform, StyleSheet } from "react-native";

export const theme = {
  paper: "#f4f0e6",
  ink: "#1c1915",
  green: "#1f4d3a",
  line: "#c8bfb0",
  card: "#fffdf8",
  warning: "#8a2b2b",
};

export const styles = StyleSheet.create({
  page: { flex: 1, backgroundColor: theme.paper },
  column: { width: "100%", maxWidth: 720, alignSelf: "center", padding: 24, gap: 16 },
  title: { fontSize: 34, lineHeight: 40, fontWeight: "700", color: theme.ink },
  body: { fontSize: 18, lineHeight: 28, color: theme.ink },
  label: { fontSize: 16, lineHeight: 22, fontWeight: "600", color: theme.ink },
  button: { backgroundColor: theme.green, borderRadius: 8, paddingVertical: 14, paddingHorizontal: 16 },
  buttonText: { color: theme.paper, fontSize: 18, lineHeight: 24, fontWeight: "600", textAlign: "center" },
  secondary: { backgroundColor: theme.card, borderWidth: 1, borderColor: theme.green },
  secondaryText: { color: theme.green },
  input: {
    borderWidth: 1,
    borderColor: theme.line,
    backgroundColor: theme.card,
    borderRadius: 8,
    padding: 12,
    fontSize: 18,
    color: theme.ink,
  },
  area: { minHeight: 180, textAlignVertical: "top" },
  error: { color: theme.warning, fontSize: 16, lineHeight: 22 },
  report: {
    fontSize: 17,
    lineHeight: 26,
    color: theme.ink,
    fontFamily: Platform.select({ web: "Georgia, serif", default: undefined }),
  },
  row: { gap: 8 },
});

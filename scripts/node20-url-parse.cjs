const { URL } = require("node:url");

if (typeof URL.parse !== "function") {
  URL.parse = function parse(url, base) {
    try {
      return new URL(url, base);
    } catch {
      return null;
    }
  };
}

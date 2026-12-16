// Dates are always shown in UK format and UK time, whatever the server's or
// the browser's time zone, for example "16 Dec 2026, 14:05".
const ukDateTime = new Intl.DateTimeFormat("en-GB", {
  timeZone: "Europe/London",
  day: "numeric",
  month: "short",
  year: "numeric",
  hour: "2-digit",
  minute: "2-digit",
  hourCycle: "h23",
});

export function formatUkDateTime(iso: string): string {
  return ukDateTime.format(new Date(iso));
}

export function plural(count: number, one: string, many: string): string {
  return `${count} ${count === 1 ? one : many}`;
}

#!/usr/bin/env python3
"""XC_DM v013: {days} placeholder in the expiry reminder message (days left,
rounded up, at least 1), next to the stock {date} and {line}."""
import sys, pathlib
R = pathlib.Path(sys.argv[1]) / 'src'
def sub(path, old, new):
    p = R / path; s = p.read_text()
    if s.count(old) != 1: sys.exit(f"MISMATCH {path}")
    p.write_text(s.replace(old, new))
sub('Domain/Alert/ExpiryReminders.php',
    "return strtr($rText, ['{date}' => date('Y-m-d', $rExpires), '{line}' => $rLine]);",
    "return strtr($rText, ['{date}' => date('Y-m-d', $rExpires), '{line}' => $rLine, '{days}' => (string) max(1, (int) ceil(($rExpires - time()) / 86400))]);")
sub('Domain/Alert/ExpiryReminders.php',
    "/** The subscriber's message (MAG, Telegram): {date} its end, {line} the line's username. */",
    "/** The subscriber's message (MAG, Telegram): {date} its end, {days} the days left, {line} the line's username. */")
sub('Core/Localization/lang/en.ini',
    'reminders_message_tooltip = "What MAG devices show and Telegram sends: {date} is the end date, {line} the line\'s username."',
    'reminders_message_tooltip = "What MAG devices show and Telegram sends: {date} is the end date, {days} the days left, {line} the line\'s username."')
print("ALL OK")

#!/usr/bin/env python3
"""Sinh ca kiểm thử cho keymap: mã hoá ngược từ tiếng Việt thành phím Telex.

  gen_cases.py <telex_test_suite.csv> <huyền> <ngã> > cases.tsv

Lấy các từ có dấu trong cột expected_output của corpus XKey, cộng thêm danh sách từ
có chữ v/q/f/x (để chắc phím dấu mới không ăn mất chữ cái), mỗi dòng: phím<TAB>từ mong đợi.
"""
import csv, sys, unicodedata

TONE = {"\u0301": "s", "\u0300": None, "\u0309": "r", "\u0303": None, "\u0323": "j"}  # None: lấy từ tham số
MOD = {("a", "\u0302"): "aa", ("e", "\u0302"): "ee", ("o", "\u0302"): "oo",
       ("a", "\u0306"): "aw", ("o", "\u031b"): "ow", ("u", "\u031b"): "uw"}
VOWELS = set("aeiouy")

# Từ có v/q (phụ âm), x (phụ âm đầu) và chữ không dấu: v/q/x không được bị hiểu thành dấu.
EXTRA = """vào việt vui vẫn về vợ vừa vậy văn với vòng vịt vũ võ vỡ
qua quá quả quý quên quyển quốc quận quỳnh quẫn quỹ quạ
xin xa xanh xem xưa xuống xấu xã xẻ xỉu xõa
những nhưng thì là đã mà ngã nghĩ cũng rồi gì nữa đều dễ kỹ mỗi
ư ừ ửa ưa ướt ước ừng ưng tư từ tử thư người mười trường đường""".split()

def encode(word, huyen, nga):
    tone_key = ""
    keys = []
    nfd = unicodedata.normalize("NFD", word)
    chars = []  # (base, [dấu phụ])
    for ch in nfd:
        if unicodedata.combining(ch):
            chars[-1][1].append(ch)
        else:
            chars.append([ch, []])
    i = 0
    while i < len(chars):
        base, marks = chars[i]
        mod = None
        for m in marks:
            if m in TONE:
                t = TONE[m]
                tone_key = t if t else (huyen if m == "\u0300" else nga)
            else:
                mod = m
        nxt = chars[i + 1] if i + 1 < len(chars) else None
        # ươ: gõ "uow" thay cho "uwow"
        if base == "u" and mod == "\u031b" and nxt and nxt[0] == "o" and "\u031b" in nxt[1]:
            keys.append("uo")
            chars[i + 1] = ["w", [m for m in nxt[1] if m != "\u031b"]]
            i += 1
            for m in chars[i][1]:
                if m in TONE:
                    t = TONE[m]
                    tone_key = t if t else (huyen if m == "\u0300" else nga)
            keys.append("w")
            i += 1
            continue
        if base == "đ":
            keys.append("dd")
        elif mod:
            keys.append(MOD[(base, mod)])
        else:
            keys.append(base)
        i += 1
    return "".join(keys) + tone_key

def main():
    corpus, huyen, nga = sys.argv[1], sys.argv[2], sys.argv[3]
    words = set(EXTRA)
    with open(corpus, encoding="utf-8") as f:
        for row in csv.DictReader(f):
            for w in row["expected_output"].split(" / "):
                w = w.strip()
                if w and w.isalpha() and w == w.lower() and unicodedata.normalize("NFD", w) != w and "đ" != w:
                    if all(c.isalpha() for c in w):
                        words.add(w)
    for w in sorted(words):
        print(f"{encode(w, huyen, nga)}\t{w}")

main()

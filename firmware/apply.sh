#!/bin/sh
set -eu
[ "$#" = 2 ] || { echo '用法：sh apply.sh 原厂文件 新文件' >&2; exit 2; }
input=$1
output=$2
hash() { shasum -a 256 < "$1" | awk '{print $1}'; }
[ "$(hash "$input")" = a963eb699fdcbd2a31c070b6cd4d42818ca142b9da4712b619e9b9ad75095c37 ] || { echo '原厂文件校验不匹配。' >&2; exit 1; }
[ ! -e "$output" ] || { echo '输出文件已存在，请另选文件名。' >&2; exit 1; }
temp=$(mktemp "$(dirname "$output")/.rc6.XXXXXX")
trap 'rm -f "$temp"' EXIT
/usr/bin/bspatch "$input" "$temp" "$(dirname "$0")/RC6.bsdiff"
[ "$(hash "$temp")" = b867d31d38c8407bb382f5eb22673bff48eace86d147878a76375cd88ed4435d ] || { echo 'RC6 校验失败。' >&2; exit 1; }
ln "$temp" "$output"
echo 'RC6 已生成，SHA-256 校验通过。'

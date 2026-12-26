# Компиляторы C для 8080

С ними сравнивался код BEST-C. Архивы лежат в том виде, в каком скачаны
26.12.2026; контрольные суммы — в `SHA256SUMS` (`shasum -a 256 -c SHA256SUMS`).
Архивов Aztec C в репозитории нет (см. условия ниже): их нужно скачать по
ссылкам в `vendor/aztec-c/`.
Для сборки `C.PKI` они не нужны. Сравнение запускает `just compare`; компилятор,
архива которого нет, пропускается.

| Файл | Что это | Откуда |
| --- | --- | --- |
| `bds-c/bdsc-all.zip` | BDS C 1.60 с исходниками, BDS Z 2.0 | https://www.bdsoft.com/dist/bdsc-all.zip |
| `aztec-c/az80106d.zip` | Aztec C 1.06D | http://www.clipshop.ca/Aztec/az80106d.zip |
| `aztec-c/az80105f.zip` | Aztec C II 1.05c | http://www.clipshop.ca/Aztec/az80105f.zip |
| `c80/c80v31.zip` | C/80 3.1, The Software Toolworks | http://www.retroarchive.org/cpm/lang/c80v31.zip |
| `small-c/main.c` | Small-C 1.1, исходный текст | https://github.com/trcwm/smallc_v1 (`ecf3ca8`) |

## Условия распространения

- **BDS C** — передан автором, Leor Zolman, в общественное достояние
  20.09.2002 (`source/Readme.txt` в архиве).
- **C/80** — бесплатное распространение разрешено при сохранении уведомления:

  > Copyright (c) 1980-1984 Walter Bilofsky; reproduced by permission. This
  > copyrighted software may be freely used and distributed provided that
  > (a) there is no charge for the software, and (b) this notice accompanies
  > each copy of the software.

- **Aztec C** — права у Harry Suckow. Разрешение на распространение дано сайту
  Aztec C Museum, для образовательных целей; о других сайтах и репозиториях
  в нём не говорится.
- **Small-C 1.1** — Ron Cain, Dr. Dobb's Journal № 45, 1980. В репозитории,
  откуда взят текст, лицензия не указана.

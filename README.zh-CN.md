# keyboard-blindbox 🎁

敲 Enter 随机掉一句名言，productivity +0.1%。

> 给 seriousness 一点不 seriousness。

每 10 次 Enter，终端里掉一行：**1 个 mood emoji + 中文 + 破折号 + 出处**。

```
🟢 保持简单。 —— 原创
🔵 睡一觉，bug 说不定就自己好了——通常不会。 —— 原创
⚪ debug 是与过去的自己对质。 —— 原创
```

emoji 按 mood 取：up 🟢 / down 🔵 / neutral ⚪（emoji 后一个空格）。默认纯文本；要 ANSI 颜色再加 `--color`（up 绿 / down 蓝 / neutral 灰）。
不吞 Enter、不动光标、不碰补全和历史；每次按键只用 zsh 内建，不 fork 任何进程。

## 一行安装

```sh
git clone https://github.com/Xendr1a/keyboard-blindbox.git ~/.keyboard-blindbox && ~/.keyboard-blindbox/install.sh
```

需要 zsh 5.x。python3 只在安装时用一次：把 `quotes.json` 编译成 zsh 数组。装完开个新终端，或 `exec zsh`。

## 关掉 / 调教

```sh
blindbox --off            # 本 shell 静音，Enter 照常
blindbox --on             # 回来
blindbox --rate 5         # 每 5 次 Enter 一句（默认 10）
blindbox --mood up        # 只看 up：up|down|neutral|any
blindbox --color          # 额外给整行上 ANSI 颜色（默认关，emoji 一直都在）
blindbox --no-color       # 回到纯文本 + emoji
blindbox --status         # 当前设置（不带参数也是它）
```

运行时设置按 shell 生效，不写配置文件。想永久改，在 `.zshrc` 的受管区块**之前**写：

```sh
export BLINDBOX_RATE=5
export BLINDBOX_MOOD=down
export BLINDBOX_COLOR=1   # 想默认带颜色就写这行
```

## 它动了哪些文件

| 路径 | 作用 |
|---|---|
| `~/.zshrc` | 一个受管区块 `# >>> keyboard-blindbox >>>` … `# <<< keyboard-blindbox <<<`，改前备份到 `~/.zshrc.keyboard-blindbox.bak` |
| `~/.local/share/keyboard-blindbox/quotes.zsh` | 安装时由 `quotes.json` 生成，启动时一次性读入 zsh 数组 |
| `~/.local/share/keyboard-blindbox/blindbox.zsh` | ZLE widget 与 `blindbox` 命令 |
| `~/.local/share/keyboard-blindbox/state` | 安装状态，卸载时用它把 `.zshrc` 还原 |

重复安装幂等（区块原位替换、内容没变就不写）。`~/.keyboard-blindbox/install.sh --uninstall` 精确删掉区块和上述生成文件；`.zshrc` 没被手改过就与安装前逐字节一致。

## 它是怎么不卡的

- widget 包住 `accept-line`，最后一行永远是 `zle .accept-line`：Enter 一定到达 shell，光标/补全/历史都不经过我们。
- 按键路径只有一次取模计数和一次置位；名言在 `precmd` 里打印（命令结束后、下个提示符前），所以不重绘 ZLE 缓冲区，也不会把输出插进你正在编辑的行。
- `--rate N` 是取模不是概率：第 N、2N、3N… 次 Enter 必掉，`--rate 3` 就是每三次一次。
- 输出先拼 emoji + 文本，只有 `--color` 时才套 ANSI；emoji 是普通 UTF-8 字符，没有 emoji 字体/`LC_ALL=C` 也只是显示成方框或原样，不报错。
- JSON 解析只在安装时发生；运行期数据是 `quotes.zsh` 里的数组，按键不做任何 `$(...)`、外部命令或子进程。

已知取舍：同一时刻只能有一个 widget 拥有 `accept-line`；若你还装了别的包 `accept-line` 的插件，二者需手动合并。`printf` 不带换行的输出后面，名言可能接在同一行。

## 测试

```sh
./tests/run.sh
```

在临时 `HOME` 里装一遍，用 pty 驱动真正的 `zsh -i`，验证：按 rate 才掉话、Enter 不被吞、`--off` 后无输出、三种 mood 各出对应 emoji 且内容与 `quotes.json` 一致、`--color` 只加 ANSI 不改 emoji、`LC_ALL=C` 下仍正常输出、重复安装幂等、卸载后 `.zshrc` 与安装前逐字节一致（含原文件无结尾换行的情况）。

## 内容

`quotes.json` 共 120 条，字段 `{zh, en, src, mood}`。`src` 全部填写：

- 原创：标 `原创`（本仓库自行撰写）；
- 公共领域或广泛署名短句：标作者 + 出处（如 `Meditations`、`Go Proverbs`、`Zen of Python`）；
- 常见但出处存疑的：如实标 `attributed`。

没有自编名言，没有受版权保护的长段落。

## License

MIT，见 [LICENSE](LICENSE)。

> English: [README.md](README.md)

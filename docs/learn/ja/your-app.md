---
title: "使ってみる 第4話: 自分のアプリで動かす"
---

::: summary この話の内容
ソラが、自分の Rails アプリに sigfactory を入れる。最初の結果の読み方から、CI で動かすところまで。
:::

## 1. 入れる

**ソラ**: 何から始めればいい?

**ハル**: `Gemfile` の開発用グループに足して、コマンドを 2 つ動かすだけ。

```ruby
group :development do
  gem "sigfactory", require: false
end
```

```sh
bundle install
bundle exec sigfactory init
```

**ハル**: Ruby は 4.0 以上。sigfactory はまだ 1.0 の前だから、まず手元で試してみて。

**ソラ**: ここに出てくるのと、同じ結果になる?

**ハル**: 今リリースされている 0.3.0 だと、出てくるものが違う。この会話は、GitHub にある開発中の版で確かめているから。
同じ版で試すなら、`gem` の行をこう変える。

```ruby
gem "sigfactory",
  github: "meganemura/sigfactory",
  require: false
```

**ハル**: 途中で、アプリを一度起動するよ。

**ソラ**: 起動するの? コードを読むだけのツールだと思ってた。

**ハル**: コードの検査は、読むだけ。動かさずに調べるので、静的解析と呼ばれる。
起動するのは、その前の準備のため。

**ハル**: Rails のモデルは、`email` のようなメソッドを、起動したあとに用意する。
モデルのコードを読んでも、どこにも書いていないんだ。

**ハル**: だから起動したアプリに、どんなモデルとメソッドがあるかを聞いて、ファイルに書いておく。くわしくは [第6話（アプリの起動と型）](the-running-app.md) で。

**ハル**: Rails 8.1 以上で SQLite か PostgreSQL を使うアプリなら、データベースはたいてい止まっていてもいい。テーブルのことは `db/schema.rb` か `db/structure.sql` から読む。

**ハル**: データベースのビューのように、そのファイルだけでは決まらないテーブルがあるアプリ、それより古い Rails のアプリ、MySQL などを使うアプリでは、データベースにつながるようにしておく。

**ソラ**: 動いた! いろいろ出てきたよ。

```
wrote Steepfile
wrote config/sigfactory.rb
wrote .sigfactory/facts.json (8 models)
wrote 640 files in sig/sigfactory
wrote .sigfactory/baseline.json
```

**ハル**: 開発に使っている Ruby 4.1 で Shop アプリを動かしたときの出力を抜き出したよ。ファイルの数は Ruby のバージョンや使う gem によって変わるよ。

**ソラ**: 640 個もファイルができてる。読まなきゃだめ?

**ハル**: 読まなくていい。sigfactory が書いて、sigfactory が直すファイルだから。手で直すこともない。

**ソラ**: もう Steep を使っているアプリでは、設定をやり直すの？

**ハル**: ううん。今ある `Steepfile`、自分で書いた RBS、RBS コレクションは、そのまま使えるよ。sigfactory は、そこにないものだけを書くんだ。

**ハル**: 書くのはふつうの RBS なので、`steep check` でも読める。`sigfactory check` は、中で型チェッカーを動かして、結果をモデルの言葉に直す。

## 2. 最初の結果

**ソラ**: そのあとに、こう出た。

```
Order has no column staus.
Did you mean status?
1 diagnostic (33 in the baseline)
```

**ソラ**: diagnostic は「指摘」のことかな。打ち間違いは直すとして……「33 in the baseline」って何?

**ハル**: 前からあるアプリに検査を入れると、最初はたくさん出ることが多い。
その全部を直すまで使えないとしたら?

**ソラ**: あきらめる。

**ハル**: だから、前からある指摘は **ベースライン(baseline)** という一覧に記録しておく。
これから新しく増えたものだけを、見せてくれる。

**ソラ**: 打ち間違いも、ベースラインに入って見えなくなるの?

**ハル**: カラムや関連の間違いは入れない。直すまで毎回出る。

**ハル**: 入るのは、「`nil` かもしれないものに `name` を呼んでいる」のような型の指摘や、「この呼び出しは調べられなかった」というお知らせ。お知らせのほうは、次の話でくわしく。

**ソラ**: もし、その指摘のほうが間違っていたら? ずっと出続けるの?

**ハル**: その行の終わりに `# steep:ignore` と書けば、そこだけ黙る。

## 3. いつもの流れ

**ソラ**: `status` に直したよ。

```
$ bundle exec sigfactory check
0 diagnostics (31 in the baseline)
```

**ハル**: +🎉

**ソラ**: 33 が 31 になってる。

**ハル**: 直した行は、こうなっていた。

```ruby
Order.where(customer: @customer, status: %w[paid shipped])
     .order(placed_at: :desc).includes(:line_items)
```

**ハル**: `where` が間違っている間は、うしろの `.order` と `.includes` も「調べられない」に数えられていた。直したら、その 2 つも調べられるようになったんだ。

**ハル**: `check` は、今も残っている分だけを数える。直った 2 つを記録のファイルからも消すには、`sigfactory baseline` を動かす。

::: pin
| いつ | コマンド |
| --- | --- |
| コードを書いたら | `sigfactory check` |
| 前からある指摘が直ったら | `sigfactory baseline` |
| CI では | `sigfactory check --frozen` |
:::

**ソラ**: `check` の前に、RBS を作り直さなくていいの?

**ハル**: `check` が自分でやる。カラムを足したら、次の `check` で気づいて、アプリに聞き直す。

## 4. CI で動かす

**ハル**: CI は、GitHub などに push するたびに、テストや検査を自動で動かすしくみだね。

**ソラ**: `--frozen` をつけると、何が違うの?

**ハル**: RBS を書き換えない。`check` と同じようにアプリに聞いて、コミットしてある RBS が今のアプリと合うか比べる。

**ソラ**: じゃあ、新しい RBS をコミットし忘れたら?

**ハル**: 古いファイルの名前を教えて、止まる。環境の部分を省いて、途中で改行したよ。

```
$ bundle exec sigfactory check --frozen
sigfactory: sig/sigfactory/order.rbs is not
what sigfactory rbs writes here
…
run sigfactory rbs and commit sig/sigfactory/
```

**ハル**: だから、`Steepfile`、`config/sigfactory.rb`、`.sigfactory/`、`sig/sigfactory/` はコミットしておく。

**ソラ**: 640 個のファイルも?

**ハル**: うん。そうすれば、アプリを起動しなくても型を読めるし、型がどう変わったかも差分で見える。
アプリに聞いたメモの `facts.json` は git に入れない。なければ sigfactory が作り直す。

**ソラ**: :ok:

::: unpin
:::

::: summary ソラのまとめ
- `init` で、設定から最初のチェックまで終わる。
- 前からある指摘はベースラインに記録される。新しい間違いだけが出る。
- カラムと関連の間違いは、ベースラインに入らない。
- CI は `check --frozen`。コミットした RBS が古いと止まる。
:::

**ソラ**: 新しいクラスを書いたら、「調べられません」って言われた。

**ハル**: [次の話](unknowns.md) で直してみよう。

---
title: "使ってみる 第2話: 自分のアプリで動かす"
---

::: summary この話の内容
ソラが、自分の Rails アプリに sigfactory を入れる。最初の結果の読み方から、CI で動かすところまで。
:::

## 1. 入れる

**ソラ**: 何から始めればいい?

**ハル**: `Gemfile` の開発用グループに足して、2 行動かすだけ。

```ruby
group :development do
  gem "sigfactory", require: false
end
```

```sh
bundle install
bundle exec sigfactory init
```

**ハル**: Ruby は 3.4 以上。途中でアプリを起動するよ。`db/schema.rb` か `db/structure.sql` があって、SQLite か PostgreSQL を使うアプリなら、データベースは止まっていてもいい。

**ソラ**: 起動するの? コードを読むだけの、静的解析だと思ってた。

**ハル**: コードの検査は、読むだけの静的解析だよ。
起動するのは、その前の準備のため。

**ハル**: Rails のモデルは、`email` のようなメソッドを、起動したあとにデータベースのテーブルのカラムから用意する。
コードを読んでも、どこにも書いていないんだ。

**ハル**: だから起動したアプリに、どんなモデルとカラムがあるかを聞いて、ファイルに書いておく。くわしくは [第4話](04-the-running-app.md) で。

**ソラ**: 動いた! いろいろ出てきたよ。

```
wrote Steepfile
wrote config/sigfactory.rb
wrote .sigfactory/facts.json (8 models)
wrote 573 files in sig/sigfactory
wrote .sigfactory/baseline.json
```

**ハル**: サンプルの Shop アプリでも、こうなる。10 秒くらいだった。

**ソラ**: 573 個もファイルができてる。読まなきゃだめ?

**ハル**: 読まなくていい。sigfactory が書いて、sigfactory が直すファイルだから。手で直すこともない。

## 2. 最初の結果

**ソラ**: そのあとに、こう出た。

```
Order has no column staus.
Did you mean status?
1 diagnostic (65 in the baseline)
```

**ソラ**: 打ち間違いは直すとして……「65 in the baseline」って何?

**ハル**: 今あるアプリに検査を入れると、最初はたくさん出ることが多い。
その全部を直すまで使えないとしたら?

**ソラ**: あきらめる。

**ハル**: だから、前からある指摘は **ベースライン(baseline)** という一覧に記録しておく。
これから新しく増えたものだけを、見せてくれる。

::: big
これからを守る
:::

**ソラ**: 打ち間違いも、ベースラインに入って見えなくなるの?

**ハル**: カラムや関連の間違いは入れない。直すまで毎回出る。

**ハル**: 入るのは、Steep がそのまま言ったことや、調べられなかった呼び出し。

## 3. いつもの流れ

**ソラ**: `status` に直したよ。

```
$ bundle exec sigfactory check
0 diagnostics (63 in the baseline)
```

**ハル**: +🎉

**ソラ**: 65 が 63 になってる。

**ハル**: 打ち間違いのせいで調べられなかった続きの部分も、一緒に直ったんだ。
そういうときは `sigfactory baseline` で、直った分を一覧から消す。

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

**ソラ**: CI の `--frozen` は、何が違うの?

**ハル**: アプリを起動しない。コミットしてあるファイルだけで調べる。だから、データベースもいらない。

**ソラ**: じゃあ、作り直すのを忘れてコミットしたら?

**ハル**: 古いと教えて、止まる。

```
$ bundle exec sigfactory check --frozen
sigfactory: db/schema.rb changed since
.sigfactory/facts.json was written;
run sigfactory rbs
```

**ハル**: だから、`Steepfile`、`config/sigfactory.rb`、`.sigfactory/`、`sig/sigfactory/` はコミットしておく。

**ソラ**: :ok:

::: unpin
:::

::: summary ソラのまとめ
- `init` で、設定から最初のチェックまで終わる。
- 前からある指摘はベースラインに記録される。新しい間違いだけが出る。
- カラムと関連の間違いは、ベースラインに入らない。
- CI は `check --frozen`。アプリもデータベースも起動しない。
:::

**ソラ**: 新しいクラスを書いたら、「調べられません」って言われた。

**ハル**: [次の話](03-unknowns.md) で直してみよう。

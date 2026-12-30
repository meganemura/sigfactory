---
title: "使ってみる 第4話: 自分のアプリで動かす"
---

::: summary この話の内容
ソラが、自分の Rails アプリに sigfactory を入れる。最初の結果の読み方から、CI で動かすところまで。
:::

## 1. 入れる

**ソラ**: エージェントが書いた変更をレビューするとき、自分のアプリでも `nil` にメソッドを呼んでいないか調べたい。何から始めればいい?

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

**ソラ**: `init` が止まって、`[y/N]` と聞いてきたよ。

**ハル**: 途中で、アプリを一度起動するからだよ。起動すると、アプリのコードが手元のコンピュータで動く。だから sigfactory は、許可したフォルダでしか起動しない。自分のアプリなら `y` でいい。このフォルダでは、もう聞かれないよ。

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

**ソラ**: `init` のあとで[第1話（最後の注文と nil）](the-typo.md)の `Receipt` を追加して、`bundle exec sigfactory check` を動かしたよ。最初の指摘と件数はこうだった。

```
Not confirmed (1): …
app/services/receipt.rb:4:24: [error]
Type `(::Order | nil)` does not have method `total`
0 diagnostics, 1 not confirmed (31 in the baseline)
```

**ソラ**: `total` の指摘が 1 件。`not confirmed` って書いてあるのはなぜ?

**ハル**: 「確認できていない」という意味だよ。型を見ると、注文は `nil` かもしれない。でも、注文のないお客さんが本当にいるかどうかは、コードからは分からない。そういう指摘は分けて並べて、コマンドも失敗にしないんだ。カラム名の間違いなら失敗になるよ。

**ソラ**: じゃあ、決めるのは私だね。注文のないお客さんはいるから直そう。`31 in the baseline` は何?

**ハル**: 前からあるアプリに検査を入れると、最初はたくさん出ることが多い。
その全部を直すまで使えないとしたら?

**ソラ**: あきらめる。

**ハル**: だから、前からある指摘は **ベースライン(baseline)** という一覧に記録しておく。
これから新しく増えたものだけを、見せてくれる。

**ソラ**: じゃあ、最初から `last_order.total` があったら?

**ハル**: `nil` かもしれない値への呼び出しはベースラインに入ることがあるよ。今回はあとから書き足したから、新しい指摘として見えたんだ。カラム名や関連名の間違いはベースラインに入らないよ。

## 3. いつもの流れ

**ソラ**: 注文がないときは金額も `nil` でいいから、`customer.last_order&.total` に直したよ。

```
$ bundle exec sigfactory check
0 diagnostics (31 in the baseline)
```

**ソラ**: 新しい指摘は消えた。前からある 31 件はそのままだね。

**ハル**: うん。前からあった指摘も直したら、`sigfactory baseline` で記録を更新しよう。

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

**ソラ**: CI では、だれが `y` と答えるの?

**ハル**: 答える人がいないから、そのジョブに `SIGFACTORY_ALLOW_BOOT=1` を設定しておく。CI は、もともとアプリのテストを動かす場所だしね。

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

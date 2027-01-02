<p align="center">
  <img src="./docs/sigfactory.svg" alt="sigfactory" width="256">
</p>

# sigfactory

**Verified RBS Generation ｜ Ruby と Rails のための RBS 生成と形式検証**

起動した Rails アプリから RBS を生成し、Steep でクエリやメソッド呼び出しの誤りを見つけます。
ライブラリの一部の型契約について、候補を選び、根拠を失った型を撤回し、出力したシグネチャを検査する規則を Lean 4 で証明しています。

[証明の範囲](docs/verified-rbs-generation.md)に、前提と開発時の検査をまとめています。
利用者が Lean をインストールする必要はありません。
実行時の情報収集、RBS のパース、その他の生成経路はこの証明の対象外です。

[![Verified share of all generated shop methods](https://img.shields.io/endpoint?url=https://meganemura.github.io/sigfactory/badge-verified.json)](https://meganemura.github.io/sigfactory/ja/#verified)
[![Methods with a type](https://img.shields.io/endpoint?url=https://meganemura.github.io/sigfactory/badge-typed-methods.json)](https://meganemura.github.io/sigfactory/ja/)
[![False findings](https://img.shields.io/endpoint?url=https://meganemura.github.io/sigfactory/badge-false-lines.json)](https://meganemura.github.io/sigfactory/ja/)
[![Lean theorems](https://img.shields.io/endpoint?url=https://meganemura.github.io/sigfactory/badge-theorems.json)](https://meganemura.github.io/sigfactory/ja/)

検証率のバッジは、サンプルアプリ（shop）で生成した全メソッドのうち、出力まで直接検証した割合です。
その他のバッジと[ダッシュボード](https://meganemura.github.io/sigfactory/ja/)の数値は、コミットを固定した[対象アプリ](docs/goals.md#target-applications)で定期的に計測した結果です。
その他のバッジには、1 つ目の対象アプリである CodeTriage の値を表示しています。
各指標の定義は [docs/metrics.md](docs/metrics.md) にあります。

sigfactory は、起動した Rails アプリからモデル情報を読み取り、カラムや関連の RBS シグネチャと JSON 形式のメタデータ（facts）を生成します。
たとえば、最後の注文がないお客さんに注文金額を表示しようとすると、`sigfactory check` が実行前に `nil` へのメソッド呼び出しを指摘します。
アプリが ID に[独自の型](docs/rules/README.ja.md#独自の属性型)を使っていれば、別テーブルの ID の誤用も検出できます。
`sigfactory check` は Steep を実行し、これらのエラーをモデルの用語で分かりやすく書き換えて報告します。

また、アプリ内のその他のクラスやモジュールについても、構造を正確に反映し型を `untyped` としたスケルトンを生成します。
そのため、独自の RBS がないアプリでも、初回からクラス未宣言のエラーに埋もれず、実行できない呼び出しを見つけられます。

## ドキュメント

- [会話でわかる sigfactory](https://meganemura.github.io/sigfactory/learn/ja/): RBS と Lean をゼロから説明し、sigfactory の現在地までたどる短い会話
- [RBS を使っている人に向けた sigfactory の紹介](https://meganemura.github.io/sigfactory/learn/ja/for-rbs-users.html): rbs、Steep、rbs_rails、TypeProf などとの関係と、まだできないこと
- [コマンドリファレンス](docs/commands/README.ja.md): `init`、`rbs`、`check`、`baseline`、`unchecked`、`untyped`、`stats`、`facts` の詳細
- [生成される型定義と Rails の機能別対応](docs/signatures/README.ja.md): スケルトン、Rails の各機能、テスト、ブロックの self 型
- [呼び出しへの指摘とアプリの RBS の修正](docs/diagnostics/README.ja.md): エラーメッセージの書き換えとアプリ自身の RBS の誤り検出
- [型付けの規則と制約](docs/rules/README.ja.md): 読み書きの型、独自型、`untyped` のまま残るもの
- [用語](docs/terms/README.ja.md): 文書と報告で使う言葉の意味（日本語と英語）

## 動作環境

Ruby 4.0 以上と Steep 2.2 が必要です。
sigfactory は Ruby 4.1 で開発し、4.1 と 4.0 でテストしています。
Rails 8.1.4.1 と SQLite で動作を確認しています。

Ruby 3.4 にも gem はインストールできますが、テストはしておらず、動作は保証しません。
今後のリリースで動かなくなることがあります。

sigfactory はモデル情報を読み取るために `bin/rails runner` でアプリを起動します（`init`、`facts`、`rbs` と、facts が未生成または古いときの `check`）。
テーブル定義は `db/schema.rb` または `db/structure.sql` から読み取るため、Rails 8.1 以上で SQLite または PostgreSQL を使うアプリでは、データベースが停止していても動作します。
データベースへ問い合わせるのは、ビューや Active Record が知らない型のカラムなど、スキーマファイルだけでは確定できないテーブルだけです。
それ以外のアダプタを使うアプリ、カラムの型が変わり得る形でアダプタを拡張しているアプリ、あるいはより古い Rails のアプリでは、接続できるデータベースが必要です。

## クイックスタート

アプリの `Gemfile` に sigfactory を追加します。

```ruby
group :development do
  gem "sigfactory", require: false
end
```

`bundle install` のあと、`sigfactory init` を実行すると、初回の型検査までを 1 コマンドでセットアップできます。

```sh
bundle install
bundle exec sigfactory init
```

アプリで最初に実行したコマンドは、すぐにはアプリを起動しません。
アプリを起動すると、そのコードが手元のコンピュータで動くため、sigfactory は[起動してよいかをフォルダごとに一度だけ尋ねます](docs/commands/README.ja.md#sigfactory-allow-と-sigfactory-disallow)。
コーディングエージェントには答える端末がないので、アプリを信頼できると判断したら `bundle exec sigfactory allow` を一度実行しておいてください。

sigfactory は RBS コレクションなしでも動作します。
Rails や他の gem のシグネチャは、起動したアプリから構造を読み取って生成し、型が分からない箇所を `untyped` にします。
アプリに `rbs_collection.yaml` がある場合はそのまま活用し、コレクションに含まれない部分だけを sigfactory が補います。

`init` の完了時には、コミット対象となるファイル（`Steepfile`、`config/sigfactory.rb`、`.sigfactory/`、`sig/sigfactory/`）が表示されます。
`.sigfactory/` のうち git にコミットするのはベースラインだけです。
アプリから読み取った facts（`.sigfactory/facts.json` と `.sigfactory/facts/`）は数十 MB になることがあり、存在しなければ sigfactory が自動で再生成するため、sigfactory が書き出す `.sigfactory/.gitignore` で git の管理対象から除外しています。
`sig/sigfactory/` のシグネチャは git にコミットします。
これにより、エディタやコーディングエージェント、Steep 単体でもアプリを起動せずに型を参照でき、型の変化も差分で確認できます。

CI では `SIGFACTORY_ALLOW_BOOT=1 RAILS_ENV=development bundle exec sigfactory check --frozen` を実行します。
アプリのテストと同じようにアプリを起動して facts を読み取り、シグネチャは書き換えません。
実行時の `RAILS_ENV` は `sigfactory rbs` を実行するときと同じにします（指定しなければ `development` です）。
`RAILS_ENV=test` ではルートや gem の構成が変わり、生成されるシグネチャも変わってしまうためです。
コミット済みのシグネチャが現在のアプリから生成される内容と一致しない場合は、終了コード 2 で終了します。
そのため、シグネチャの更新が必要な変更は、誰かが `sigfactory rbs` を実行して結果をコミットするまで CI で失敗します。
以前の sigfactory で facts をコミットしていたアプリは、[一度だけ facts を git から除外してください](docs/commands/README.ja.md#facts-と-git)。

手動でセットアップする場合は、`sig` を読み込む `Steepfile` を用意して `sigfactory rbs` と `sigfactory check` を実行します。

```ruby
# Steepfile
target :app do
  signature "sig"
  check "app"
end
```

```sh
bundle exec sigfactory rbs
bundle exec sigfactory check
```

Shop アプリの `Customer` には、最後の注文を返す関連 `last_order` があります。お客さんがいても、注文があるとは限りません。次の例を `app/services/receipt.rb` に置きます。

```ruby
class Receipt
  def amount
    customer = Customer.first!
    customer.last_order.total
  end
end
```

生成された型は `%a{pure} def last_order: () -> ::Order?` です。`?` は `nil` も返るという意味です。`bundle exec sigfactory check` の出力から、この行の指摘を抜き出しました。

```
Needs review (1): findings of these kinds can be wrong.
app/services/receipt.rb:4:24: [error] Type `(::Order | nil)` does not have method `total`
```

この指摘は[要確認](docs/commands/README.ja.md#ほぼ確実と要確認)に入ります。
どのお客さんにも注文があるアプリかもしれず、コードからは分からないためです。

注文がないときに金額も `nil` でよければ、`customer.last_order&.total` と書きます。これでこの指摘は消えます。`untyped` の値への呼び出しは検査されません。[出力の最後の行](docs/commands/README.ja.md#最後の行の読み方)で型が分かった範囲を確認できます。

`sigfactory stats` を実行すると、検査対象ファイルの値のカバレッジ、型カバレッジ、呼び出しカバレッジ、検証カバレッジを確認できます。
CI 向けに `--json` オプションも使えます。

```
$ bundle exec sigfactory stats
Value coverage: 52.38% (22/42 places)
  calls: 12 typed, 1 partial, 9 untyped
  reads of locals: 5 typed, 1 interface, 5 untyped
  parameters: 5 typed, 1 interface, 3 untyped
  with the names of classes: 60.00% (30/50 places); without any constant: 52.38% (22/42 places)
  not in the share, names of classes: 8 typed
  not in the share, literals: 11 typed
Types: 12 class or value, 1 interface, 2 void, 6 untyped (21 declared places)
  results: 3 class or value, 0 interface, 2 void, 5 untyped
  parameters: 5 class or value, 1 interface, 0 void, 1 untyped
  instance variables: 4 class or value, 0 interface, 0 void, 0 untyped
Type coverage: 50.00% (5/10 methods)
  scope: 3 checked files (methods with a non-untyped return type count as typed; untyped skeletons and signatures with an untyped return type stay untyped)
Call coverage: 80.00% (80/100 calls)
  breakdown: 80 typed, 15 untyped, 5 error across 3 files
Verified coverage: N/A (no verification evidence at .sigfactory/verified-methods.json)
  scope: all checked files
```

サンプルアプリは `test/fixture/shop` にあります。

### 検査する範囲を選ぶ

Rails アプリでは `check_templates` が既定でオンになっています。
`check_db` も、sigfactory がマイグレーションに型を付けられるアプリでは既定でオンです。
ほかの 3 つの設定は既定でオフです。
たとえば `config/sigfactory.rb` に `Sigfactory.check_tests = true` と書いて、1 つずつ試せます。
現在の検査範囲で型が付く呼び出しを増やしたい場合は、まず `infer_types` から試してください。
ほかのファイルも検査対象に加える場合は、該当する設定をオンにします。

| 設定 | 変わること | 追加の秒数 | エラー | 警告 |
| --- | --- | ---: | ---: | ---: |
| すべてオフ | Steepfile で指定したファイルを検査する | 0 | 1 | 2 |
| `infer_types` | メソッド本体、代入、呼び出しから戻り値・インスタンス変数・引数の型を推論し、生成する RBS に反映する | 8.71 | 1 | 2 |
| `check_templates` | ビューとルートを Ruby に変換して検査し、元のファイルの行に問題を表示する | 5.31 | 1 | 3 |
| `check_tests` | テストを実行せずに `test/` と `spec/` の呼び出しを検査する | 4.90 | 1 | 2 |
| `check_db` | `db/` のマイグレーションとスキーマを読み、カラム定義の呼び出しも検査する | 10.89 | 1 | 2 |
| `check_scripts` | イニシャライザ、Rake タスク、スクリプトなど、ほかの Ruby ファイルも検査する | 11.46 | 5 | 4 |

サンプルアプリ（shop）で Ruby 4.0 と scarp 0.2.0 を使い、`sigfactory check --no-baseline --json` を実行しました。
この比較には実際のアプリ名もデータも含まれていません。
5 つすべてオフにしたときの検査時間は 3.15 秒でした。
各設定だけをオンにし、毎回新しい shop のコピーで最初の検査を 3 回計測した中央値を使っています。
追加の時間には、設定変更後に保存済みの facts を更新する時間も含まれます。
件数は出力されたエラーと警告の総数です。
shop のルートで `resources` が未定義と報告されるエラーのように、型の不足によって出る指摘も含まれます。

sigfactory はアプリのビューとルートを Ruby に変換して検査し、元のファイルの該当行に問題を表示します。
検査から外すには `Sigfactory.check_templates = false` を設定します。

`infer_types` をオンにすると、アプリのメソッドの引数には、呼び出しで渡している値の型が付きます。
ただし、sigfactory がそのメソッドの呼び出しをすべて見つけられた場合だけです。
gem が同じ名前のメソッドを呼ぶ可能性がある場合や、型のわからない値を渡す呼び出しがある場合は、その代わりに、メソッドが引数にどのメソッドを要求するかを記述します。
本体が必ず `name` を呼ぶ引数には、`name` を持つ RBS のインターフェースが付きます。

```rbs
def greeting: (::Sigfactory::_Needs_name person) ?{ (?) -> untyped } -> ::String
```

すると `check` は、`name` を持たない `Order` を渡すなど、確実に失敗すると分かる呼び出しをエラーとして報告します。
別の引数が真のときだけ `name` を呼ぶ場合は、その引数の値ごとにオーバーロードを生成します。
`nil` になり得る値を渡す呼び出しがある場合は、引数の型も `nil` を受け取るようにし、その呼び出しをエラーにしません。
単なる文字列のように、確実に失敗するとは言い切れない値を渡す呼び出しがある場合は、引数を `untyped` のままにし、呼び出しをエラーにしません。
インターフェースは値の具体的なクラスを示すものではないため、`sigfactory stats` はその値への呼び出しを型付きの呼び出しには含めず、`interface only` として分けて集計します。
詳しくは [本体が必要とするメソッドの interface を引数につける](docs/signatures/README.ja.md#本体が必要とするメソッドの-interface-を引数につける) を参照してください。

`Steepfile` を書き換えずにアプリのテストも検査するには、`config/sigfactory.rb` に `Sigfactory.check_tests = true` を設定します。
これにより型検査器は、`app/` を検査するターゲットで `test/` と `spec/` も検査対象に含めます。
これはメモリ上で `Steepfile` の内容を読み替えるだけで、ディスク上のファイルは変更しません。
`app/` を検査するターゲットが存在しない、複数ある、または `Steepfile` 上にターゲットのブロックが名前付きで見つからない場合はテストを検査せず、`sigfactory untyped` に理由を表示します。
sigfactory がまだ型を付けられないヘルパーをテストが呼び出すことがあるため、既定ではオフです。
テストのヘルパーが `require` する gem は、既存のクラスにメソッドを追加することがあります。
たとえば Mocha は、すべてのオブジェクトに `stubs` と `expects` を組み込みます。
こうした拡張はテストのプロセスでのみ有効なため、sigfactory はその型定義を `sig/sigfactory/_tests/` に出力し、テストを専用ターゲットで検査します。
この専用ターゲットは `app/` を検査するターゲットのコピーに `sig/sigfactory/_tests/` を加えたものです。
`app/` を検査するターゲットは、このディレクトリを読み込みません。
`sigfactory init` が生成する `Steepfile` でもこのディレクトリは除外されているため、通常の `steep check` で `app/` を検査するときも読み込まれません。

sigfactory は同じターゲットで `db/` のマイグレーションとスキーマファイルも検査します。
実行済みのマイグレーションは書き換えないため、すでに削除されたコードを呼んだまま残っていることがあります。
新しいマイグレーションの問題だけを一覧に出すには、検査を終えた最後のマイグレーションの番号を `Sigfactory.check_migrations_after = 20250101000000` のように設定します。
`sigfactory check` は、その番号より後のマイグレーションの指摘を一覧に出し、それ以前のものは件数だけを表示します。
この行を追加または変更したら、`sigfactory baseline` を実行してください。
`sigfactory init` は、アプリにある最新の番号でこの行を書き出すため、それ以降に生成するマイグレーションから検査が始まります。
`db/` 全体を検査から外すには `Sigfactory.check_db = false` を設定します。
後のマイグレーションで削除されるカラムを参照するマイグレーションは、実行時点では正しいためエラーとして報告しません。
マイグレーションはスキーマ操作のメソッドを `method_missing` 経由で呼び出し、データベース接続へ転送します。
すべてのデータベース設定が単一のアダプタを指し、マイグレーションの実行戦略が Active Record 標準のものであれば、sigfactory はアダプタのメソッドをマイグレーションに宣言します。
さらに `create_table` と `change_table` のブロック引数にアダプタが生成するオブジェクトの型を付け、`ActiveRecord::Schema[8.1].define` のブロックの `self` にも型を付けます。
これにより `t.strng` や `add_colum` といった打ち間違いをエラーとして検出できます。
それ以外の構成ではスキーマ操作のメソッドを宣言しないため、オンにすると各呼び出しがすべてエラーになります。
そのため、複数のアダプタを使うアプリ、RBS コレクションが `ActiveRecord::Migration` を宣言しているアプリ、Rails アプリではないプロジェクトでは、`check_db` は既定でオフです。

`Sigfactory.check_scripts = true` を設定すると、同じターゲットでアプリ内のほかの Ruby ファイルも検査対象にします。

`infer_types` をオンにすると、[Grape](https://github.com/ruby-grape/grape) API のルート内で参照する `params[:key]` にも、直前の `params do` ブロックから型を付けます。
`requires :id, type: Integer` があれば `params[:id]` は `Integer` になり、リクエストで空にできる場合は `nil` も含みます。
Grape の検証後にコードが書き換える可能性のあるキーは `untyped` のままになり、理由は `sigfactory untyped` に表示されます。

`infer_types` をオンにすると、`check` は `present order, with: OrderEntity` に渡されるオブジェクトと entity の定義を照合します。
entity が `expose` する名前はオブジェクトのメソッドとして存在している必要があり、`documentation: { type: Integer }` に指定した型もそのメソッドの戻り値型と一致している必要があります。
たとえば、`OrderEntity` は `nmae` を `expose` しているが `Order` にはそのメソッドがない、と指摘します。

`infer_types` をオンにすると、フォームオブジェクトのようにテーブルを持たないクラスの属性にも、`ActiveModel::Attributes` の宣言から型を付けます。
`attribute :quantity, :integer` があれば `quantity` は `Integer` または `nil` になり、変換できない値を渡す `form.quantity = Date.today` はエラーとして検出されます。
型が付くのは整数、浮動小数点数、decimal（`BigDecimal`）、真偽値、文字列です。
日付と時刻は、解釈できない値を変換せずそのまま返すため `untyped` のままにします。
起動後に実行されるコードが属性を再宣言したり、型変換を通さずに値を書き換えたりする可能性がある場合も `untyped` のままになり、該当行は `sigfactory untyped` に表示されます。
この型付けには「フォームに渡される値は Ruby 標準のクラスと同じ規則で変換できる」という前提が 1 つあり、`sigfactory assumed` で確認できます。

`infer_types` をオンにすると、[GraphQL](https://graphql-ruby.org/) の mutation や resolver が受け取る引数にも、宣言から型を付けます。
`argument :count, Integer` があれば `resolve` の `count:` は `Integer` になり、input object のリーダーメソッドにも同様に型が付きます。
型が付くのは整数、浮動小数点数、文字列、真偽値、日付、時刻、enum、input object です。
enum の型は `("paid" | "pending")` のように許容値を並べたユニオン型になります。
リストはクエリ側で要素に `nil` を含められるため `untyped` のままにします。
`ID` も、文字列でありながら整数のキーに渡して使われることがあるため `untyped` のままにします。
必須引数に型が付くのは、スキーマで `allow_legacy_invalid_variable_usages(false)` を指定しているときだけです。
この指定がない場合、graphql-ruby は必須引数に `nil` が渡るクエリの一部をログに警告を出すだけで通してしまいます。
この型付けは graphql-ruby 2.6.16 と 2.6.17 の実装を確認したうえで適用しています。
ほかのバージョンを使うアプリでは、そのバージョンの実装を確認するまで型は付きません。
`prepare` や `loads` を持つ引数や、ほかのコードから値が渡される可能性のある引数も `untyped` のままになり、理由は `sigfactory untyped` に表示されます。

`check_scripts` をオンにすると、起動したアプリが確認済みのメソッドを継承している場合、`Rails.application.configure` のブロックの `self` をアプリケーションとして検査します。
イニシャライザ全体の `self` は変更しません。

importmap-rails、Puma、SitemapGenerator は、`config/importmap.rb`、`config/puma.rb`、`config/sitemap.rb` をそれぞれ独自のオブジェクト上で評価します。
sigfactory は設定ファイルを 1 行も実行せずに、どのオブジェクト上で評価されるかを各ライブラリに問い合わせます。
そのため `pin`、`threads`、`add` などはそのオブジェクトへの呼び出しとして検査され、打ち間違いをエラーとして検出できます。
ライブラリの問い合わせ結果が単一のクラスに定まらない場合は、ファイルのトップレベルを `Object` として扱い、理由は `sigfactory untyped` に表示します。

Rake ファイルは Rake が実行するときと同じく、Rake の DSL を持つ Ruby の `main` オブジェクト上で評価されるものとして扱うため、`task` や `namespace` は `self` への呼び出しになります。
`check_scripts` の対象は `config/`、`lib/`、Rake タスク、`Rakefile`、`config.ru`、および `bin/` と `script/` にある Ruby のシバン（`#!`）で始まるスクリプトです。
これらのファイルは sigfactory がまだ型を付けていないメソッド経由で Rails や Rake を呼ぶことが多いため、既定ではオフになっています。

テストヘルパーが `rspec/rails` を読み込み、確認済みの設定が使われている場合、サンプルグループの `type:` にリテラルで指定されたシンボルに応じて request、controller、helper、routing、feature の各モジュールを組み込みます。
ヘルパーで `config.infer_spec_type_from_file_location!` を直接呼んでいる場合は、`type:` が未指定のときに限りディレクトリ名から補完します。
グループに組み込まれるのは、そのファイル自身が読み込んでいるファイルのモジュールだけです。
ファイル先頭の `require`、`Dir[Rails.root.join("spec/support/**/*.rb")].each { |file| require file }` のようなリテラルパターンの読み込み、`.rspec` の `--require` をたどります。
式で動的に計算された `type:` は推測しません。
モジュールを特定できなかった理由は `sigfactory untyped` で確認できます。

### Rails アプリのない gem

`*.gemspec` がちょうど 1 つあり `bin/rails` がないディレクトリでは、`init`、`rbs`、`check`、`untyped` がソースコードだけを解析し、プロジェクトのコードは一切実行しません。
`Steepfile` は Steep と同じように読み込みます。
sigfactory は検査対象ファイルで定義されているクラスとモジュールごとに `untyped` のスケルトンを生成します。
スケルトンにはメソッドと定数が含まれ、メンバーをシンボルリテラルで定義した `Struct.new` や `Data.define` のクラスにはリーダーメソッドと `new` も生成します。
`config/sigfactory.rb` で `Sigfactory.infer_types = true` を設定すると、メソッドの戻り値とインスタンス変数の型もコードから推論します。
`init` はこの行をコメントアウトした状態で書き出します。
`define_method`、ブロック内の `def`、`method_missing` などソースコードだけでは確定できないものは `sigfactory untyped` に一覧表示します。
`config/sigfactory.rb` は記述されたスイッチのみを読み取り、各スイッチは `true` または `false` を受け取ります。

## コマンド

どのコマンドもアプリのルートディレクトリで実行します。
オプションや終了コードの詳細は [コマンドリファレンス](docs/commands/README.ja.md) を参照してください。

| コマンド | 説明 |
| --- | --- |
| `sigfactory init` | `Steepfile`、`config/sigfactory.rb`、facts、RBS、`.sigfactory/baseline.json` をまとめて準備する |
| `sigfactory allow` | このフォルダのアプリの起動を許可する（一度だけ）。`sigfactory disallow` で取り消す |
| `sigfactory rbs` | facts とアプリ自身の RBS から `sig/sigfactory/` を生成する（入力が変わったときだけアプリを起動）。自分で書いた RBS はこのディレクトリの外に置く。中にあると sigfactory は削除せず停止する |
| `sigfactory check [PATH ...]` | facts と RBS を更新し、Steep で型検査する（`--json`、`--frozen`、`--no-baseline`） |
| `sigfactory baseline` | 既存の指摘と `untyped` 呼び出しを `.sigfactory/baseline.json` に記録する |
| `sigfactory unchecked [PATH ...]` | レシーバが `untyped` のため検査できないクエリ呼び出しと候補モデルを一覧表示する |
| `sigfactory untyped` | `untyped` のまま残した箇所、理由、対処方法を一覧表示する。シグネチャのない gem のクラスは gem ごとの件数で出し、`--all` で 1 件ずつ表示する |
| `sigfactory untyped --roots` | レシーバの型が最初に失われた原因ごとに呼び出しを 1 回ずつ数え、多い順に表示する。コードの 1 行がアプリ全体のインスタンス変数の型を止めている場合は、それらの変数への呼び出しをその行に集計する。その行が `YAML.load_stream` のようにどのクラスのオブジェクトも作れる YAML の読み込みなら、型を止めない書き方を修正案として示す。型を 1 つ書けば直る件数の予測ではない。`--json` で 1 行 1 オブジェクト出力する |
| `sigfactory untyped --lines [--passed REPORT]` | RBS を 1 行書くだけで呼び出しの型が決まるメソッドを一覧表示する。そのまま承認するだけで済むものを先に、次に候補から選ぶものを並べ、それぞれのグループ内で決まる呼び出しの多い順に表示する。型不明のレシーバをたどって引数に行き着く呼び出し数、呼び出し元の型を入れた書き始めの 1 行、private 化だけで足りるかどうかを表示し、引数に対して呼ばれているメソッドをすべて持つクラスが 3 つ以下なら候補として提示する。`sigtap run --untyped --dir DIR -- COMMAND` でテストを実行し、`sigtap report DIR --json` の出力を `--passed` に渡すと、実際に渡されたクラス・呼び出し回数・最初のテスト行も併記する。提示されるクラスは推測であり型としては書き出さない（テストが示すのはメソッドが受け取る値の一部にすぎない）。件数は 1 行で決まる上限。`--json` で 1 行 1 オブジェクト出力する |
| `sigfactory assumed [PATH ...]` | `check` が前提を置いて通した箇所（モデルのメソッドは保存済みレコードで実行されるなど）と、テスト内で `nil` になり得る値を呼んでいる箇所（テストを実行すれば分かる）と、`sig/` に手で書いた型のうち、型の分からない値が届くもの（ほかに何か所と一致するかも示す）と、同梱する各型の前提を一覧表示する。アプリで成り立たない前提があれば `config/sigfactory.rb` に `Sigfactory.does_not_hold "..."` と書くことで、それに依存する型を `untyped` のままにできる |
| `sigfactory assumed --leaks [SIGNATURE ...]` | `sig/` に手で書いた型ごとに、ほかの手書きの型がすべて正しいとしても、その型がまだ間違いになり得る箇所を一覧表示する。型の分からない値はその元の呼び出しを、リストやハッシュに後から入り得るものは `fill` として、sigfactory の規則なら型を付けない場合はその理由を示す。sigfactory が追えなかったものも `unread` として表示する。何も表示されない型は、ほかの手書きの型と `sigfactory assumed` が示す前提だけに基づく。`--json` を付けないと場所ごとに1行を表示し、手書きの型が多く依存する場所から順に並べ、例を1件と、同じ引数に `--json` を付けた全件出力の行番号を添える。進み具合は標準エラーに表示する。実行中は `sig/sigfactory/` が書き換わり、終わると元に戻る。シグネチャファイルを指定すると、同じ推論を回した後で、そのファイルの型だけを判定する。推論を省くのは `--preview` のほうである。`Sigfactory.infer_types = true` が必要 |
| `sigfactory templates DIR` | アプリのテンプレートを元の行番号を保った Ruby として書き出し、型検査器が注釈付きで読む Ruby ファイルと検出した呼び出しも合わせて出力する。リネームツール向けの形式（`templates.json`、コンパイル済みファイル、`noted/`、`calls.json`） |
| `DIR` 内のルート | Rails 8 以降では `templates.json` の `routes` に変換後のファイルを記録し、ルート定義の行にアクション呼び出しを配置する。`unsettled_routes` に変換できない宛先と理由を、各ビューの `default_render` に既定で描画されるアクションを記録する。`check_templates` をオンにするとルートも検査する |
| `sigfactory checked [--frozen] DIR` | `templates` と同じ内容を出力する（`--frozen` 指定時は `check --frozen` と同じくコミット済みシグネチャの一致も検証する）。テンプレートは `check_templates` がオンのときだけ出力する。`check` が元ファイルの代わりに読む内容であり、`Steepfile` にはアプリ内のすべての Ruby ファイル（テスト、`db/`、`config/`、Rake タスク、スクリプト）が検査対象として含まれるため、リネームツールがすべての呼び出しを把握できる |
| `sigfactory facts [--json]` | アプリを起動してモデル情報を読み取り、`.sigfactory/facts.json` と `.sigfactory/facts/` に書き出す |

## scarp による型検査

[scarp](https://rubygems.org/gems/scarp) は Rust で書かれた型検査器で、Steep 2.2 と同じ診断を出力します。
`scarp` gem が bundle に含まれ、対応プラットフォーム（Apple Silicon の macOS または glibc の Linux）のバイナリがある場合、`sigfactory check`、`baseline`、`unchecked`、`init` は自動的に scarp を使います。
サンプルアプリの検査時間は、Steep で 8.3 秒、scarp で 1.2 秒でした。

```ruby
group :development do
  gem "sigfactory", require: false
  gem "scarp", require: false
end
```

それ以外のプラットフォームや gem がない環境では Steep を使います。
`SIGFACTORY_CHECKER=steep` で Steep を強制でき、`SIGFACTORY_CHECKER=scarp` を指定すると scarp が使えない場合にエラーで停止します。
両者の結果が異なる場合は Steep が正となります。

`scarp` gem は特定の `rbs` バージョン（現在は 4.3.0）に固定されているため、Gemfile に追加すると `Gemfile.lock` の `rbs` バージョンが変わることがあります。
`rbs` が変わると、次のコマンド実行時に `.sigfactory/facts.json` が自動で更新されます（手動で更新する場合は `sigfactory facts` を実行してください）。
固定先の `rbs` に型定義が含まれない標準ライブラリが `Steepfile` に書かれている場合、sigfactory はその名前を読み飛ばし、その旨を表示します。
Steep を直接実行するとそこで止まるため、直接使う場合は `library` 行からその名前だけを外し、ほかの名前は残してください。
sigfactory は bundle 内の `require "scarp"` からのみ scarp を探すため、bundle 外にインストールした `scarp` バイナリは使いません。
別の `rbs` バージョン（4.4.1 など）を維持する必要があるアプリでは、`scarp` gem を入れずに Steep で検査してください。

## しくみ

`sigfactory facts` は、アプリ自身の bundle を使い、`bin/rails runner` 経由でアプリ内で `lib/sigfactory/reflect.rb` を実行します。
それ以外の処理は書き出された JSON を読むだけで、アプリを起動しません。

- `lib/sigfactory/declarations.rb`: アプリ自身の RBS ファイルとライブラリの型定義を読み込みます。
- `lib/sigfactory/outline.rb`: テストなど、オートローダーが読み込まない検査対象コードを Prism でソースから解析します。
- `lib/sigfactory/signatures.rb`: facts、型宣言、アウトラインから RBS を生成します。
- `lib/sigfactory/false_signatures.rb`: アプリ自身の RBS の宣言内容と、起動したアプリの実態を照合します。
- `lib/sigfactory/undefined_claims.rb`: gem の RBS が宣言しているのに、gem のどこにも定義がないメソッドを見つけます。
- `lib/sigfactory/project.rb` と `lib/sigfactory/scarp_project.rb`: Steep および scarp との橋渡しを担います。
- `lib/sigfactory/results.rb`: `config/sigfactory.rb` でオンにしたとき、アプリ自身のメソッド本体に型検査器が付けた型を、そのメソッドの戻り値型として反映します（既定ではオフです。[メソッドの本体から結果の型を書く](docs/signatures/README.ja.md#メソッドの本体から結果の型を書く) を参照してください）。

## 協力のお願い

sigfactory はまだ限られた公開アプリでしか検証できていません。
次の 3 つの協力が開発を前に進める力になります（どれもコーディングエージェントに任せられます）。

- **自分のアプリで試す**
  [Rails の型付けを試すプロンプト](docs/try-on-your-app.md) をエージェントに渡すと、型付けスキルを使い、架空の EC アプリとして報告をまとめます。
  明示的に許可するまで報告は送信されません。
- **Rails の機能に Lean の契約を追加する**
  [`verification/metrics/features/`](verification/metrics/features) のうち、モデルがない機能や対象アプリで未検証の機能がオープンな課題です。
  進め方は [CONTRIBUTING.md](CONTRIBUTING.md) を参照してください。
- **エージェントにキューの作業を任せる**
  [CONTRIBUTING.md](CONTRIBUTING.md#3-let-your-agent-work-a-queue) に、キューから issue を 1 つ取り、リポジトリのスキルで作業し、プルリクエストを開いて次の issue に進むプロンプトを用意しています。
  キューには、書くべき契約、足すべき型付け規則、検証すべきマージ済みの変更があります。

## ライセンス

MIT ライセンスです。
詳細は [LICENSE](LICENSE) を参照してください。

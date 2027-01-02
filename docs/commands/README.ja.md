# コマンドリファレンス

[sigfactory](../../README.ja.md)

どのコマンドもアプリのルートディレクトリで実行します。

## `sigfactory init`

未設定のアプリで初回の型検査までを一度に準備します。
各ステップでは不足しているものだけを作成するため、2 回目の実行では何も書き込みません。
作成したファイルや既存のファイルは 1 件ずつ 1 行で表示します。
`bin/rails` がなく `*.gemspec` が 1 つだけあるディレクトリでは、gem のソースを読むだけで準備し、何も起動しません。
`bin/rails` がないほかのディレクトリでは何も書き込みません。

1. **Steepfile の作成**
   `Steepfile` がなければ、`sig` を読み込み、`app` や `lib` のうちアプリに存在するディレクトリを検査するターゲットを 1 つ作成します。
   既存の `Steepfile` は変更しません。
   `sig/sigfactory` を読み込んでいない場合は、追加すべき行を表示します。
2. **RBS コレクションの確認**
   `rbs_collection.yaml` の作成やインストールは行わず、ネットワークにもアクセスしません。
   アプリに `rbs_collection.yaml` があるのに未インストールの場合は、`bundle exec rbs collection install` を案内して次のステップへ進みます。
3. **独自属性型の設定ファイル**
   `config/sigfactory.rb` がなければ、sigfactory が型を判別できない属性型ごとにコメントアウトされた `Sigfactory.attribute_type` 行を書き出します。
   必要な型を記入してコメントを外すと反映されます。
   `rails generate` が付けるような日時の番号のマイグレーションがあるアプリでは、最新の番号で `Sigfactory.check_migrations_after` も設定するため、それ以降に生成するマイグレーションから[検査](#実行済みのマイグレーション)が始まります。
4. **facts と RBS の生成**
   `sigfactory rbs` と同様に facts と RBS を生成します。
   - 手順 1 で `Steepfile` を新規作成していた場合は、アプリに必要な標準ライブラリ（`library "net-http"` など）を `Steepfile` に追記し、その行を表示します。
     RBS コレクションがある場合は、RBS に型定義が同梱されていてコレクションには含まれず、アプリがクラスを参照しているライブラリ（`Net::HTTP` など）を追記します。
     コレクションがない場合は、起動したアプリから呼び出せる標準ライブラリをすべて追記するため、素の Steep でも sigfactory と同じライブラリを読み込めます（詳細は [`sigfactory rbs`](#sigfactory-rbs) を参照してください）。
   - 既存の `Steepfile` は変更しません。
     コレクションを使わないターゲットでは、素の Steep に必要な `library` 行を表示します。
     後からアプリが別の標準ライブラリを使うようになった場合も、再実行するとその行を表示します。
5. **ベースラインの作成**
   `.sigfactory/baseline.json` がなければ、`sigfactory baseline` と同様にベースラインを作成し、sigfactory が書き換えた指摘と件数を表示します。
   すでにある場合は、`sigfactory check` と同じ結果を表示します。
   RBS コレクションが未インストールの場合や、`Steepfile` が `sig/sigfactory` を読み込んでいない場合は、ベースラインを作成せず理由を表示します。

最後に、コミットすべきファイルと次に使う 2 つのコマンドを案内します。
ベースラインを作成できなかった場合は終了コード 1、それ以外は 0 で終了します。

## `sigfactory allow` と `sigfactory disallow`

sigfactory はモデル情報を読み取るためにアプリを起動します。
アプリが起動時に実行するものは、すべて手元のコンピュータで、あなたの権限で動きます。
そのため sigfactory は、許可されたフォルダでだけアプリを起動します。
Rails アプリで最初にコマンドを実行すると、そのことを説明し、`Steepfile` も含めてアプリのコードを何も実行しないうちに止まります。

- 端末では `[y/N]` と尋ね、`y` と答えると続行します。
- コーディングエージェントから実行した場合など、端末がないときは終了コード 2 で終わります。
  アプリを信頼すると決めてから、アプリのルートで `bundle exec sigfactory allow` を一度実行してください。
- CI やコンテナでは、ジョブに `SIGFACTORY_ALLOW_BOOT=1` を設定します。
  `1` 以外の値や `CI=true` では許可されません。

尋ねるのはフォルダごとに一度だけで、コード、gem、sigfactory 自体が変わっても尋ね直しません。
同じリポジトリの git worktree は、元の checkout と許可を共有します。
どれか一つで許可すれば、ほかの worktree では尋ねません。
`sigfactory disallow` で許可を取り消せます。
どの worktree で実行しても、すべての worktree の許可が消えます。
同じリポジトリの別のアプリ、別の clone、移動したあとのアプリでは、改めて尋ねます。

許可は `$XDG_DATA_HOME/sigfactory/allowed/`（未設定なら `~/.local/share/sigfactory/allowed/`）に、フォルダのパスを書いたファイルとして残ります。
アプリが自分で許可を持ち込めないように、アプリの中にある許可は読みません。

次のものは、この許可の対象ではありません。

- `Gemfile` は、sigfactory が始まる前に Bundler が実行します。
  `bundle install` は gem のコードを実行することもあります。
  信頼できない clone では、どちらも実行しないでください。
- 許可したフォルダで別のブランチに切り替えても、新しい worktree を作っても、許可は有効です。
  他人のブランチを調べるときは、別の clone を使ってください。
- `bin/rails` のない gem は、コードをテキストとして読むだけなので許可は不要です。
  ただし `Steepfile` は Steep が実行します。

## `sigfactory facts [--json]`

アプリを起動してモデル情報を読み取り、`.sigfactory/facts.json` に書き出します。
`--json` を付けると標準出力にも JSON を出力します。
アプリが起動しない場合は、アプリ側のエラーと失敗した旨の 1 行を表示して終了コード 1 で終了します。

### facts と git

facts はキャッシュです。
未生成または古い場合は、sigfactory が自動で作り直します。
アプリでの初回実行時に `.sigfactory/.gitignore` を作成し、facts、`.sigfactory/results.json`（メソッド本体から推論した型）、`.sigfactory/cache/` を git の管理対象から除外します。
いずれもコードを変更するたびに変わりやすく、git に含めるとブランチ間で頻繁に衝突するためです。

以前の sigfactory で facts をコミットしていたアプリは、一度だけ次を実行して git から除外します。
最後のコミットの後に sigfactory が facts を書き換えていることがあるため、`git rm` には `-f` が要ります。
消した facts は `sigfactory rbs` が作り直します。

```sh
git rm -r -f --ignore-unmatch .sigfactory/facts.json .sigfactory/facts .sigfactory/results.json .sigfactory/.gitattributes
bundle exec sigfactory rbs
git add .sigfactory/.gitignore
```

## `sigfactory rbs`

facts とアプリ自身の RBS ファイルから `sig/sigfactory/` を生成します。

### プルリクエストの前に

アプリのルートで `bundle exec sigfactory rbs --since origin/main` を実行すると、ブランチの変更が型をどう変えたかを確認できます。
比較するのは、`origin/main` と HEAD のマージベースの内容と、今のディスク上のファイルです。
マージベースに `sig/sigfactory/` がコミットされている必要があります。
メソッドの本体から型を推論するため、`config/sigfactory.rb` で `Sigfactory.infer_types = true` を設定しておきます。

最初に、編集したメソッドのシグネチャの差分を表示します。
続いて、編集していないのにシグネチャが変わったメソッドと、新しい戻り値を受け取る呼び出し元を表示します。

終了コードの意味は次のとおりです。

- **0**: 失われた型も新しい漏れもなく、提案する書き換えもありません。
- **1**: 型が失われた場所がある、手書きの型を破りうる場所（漏れ）が増えた、または型のない戻り値に書き換えの提案があります。
- **2**: 比較を実行できませんでした。ref、マージベースのシグネチャ、アプリの設定を確認してください。

#### 型が失われた場所

マージベースでは型があり、今は `untyped` になった戻り値、引数、インスタンス変数があると失敗します。
変更が編集していない場所も対象です。
たとえば、店の名前をリテラルではなくファイルから読むように変えると、次のように表示します。

```text
Lost their type in the code that the change edits:

- lib/store.rb:9: the result of Store#read was `String` and is untyped
  from `JSON.parse(text)` (lib/store.rb:9), on a line of this change

Lost their type though the change does not edit them:

- lib/store.rb:11: the result of Store#label was `String` and is untyped
  from `JSON.parse(text)` (lib/store.rb:9), on a line of this change
```

各項目の 2 行目は、型のない値がどこから来たかを示します。
値を 1 つの行までたどれないときは `not known:` で始まり、型が付かない理由を表示します。

まず、多くの項目が示している行を見て、そこで値に型を付けます。
どんな値もありうる場合や、コードは正しいのに sigfactory が型を読み取れない場合は、次のどちらかを選びます。

- 最後に表示される RBS を `sig/` 以下のファイルに写します。
  以前の型が書かれており、sigfactory はコードがその型を守るかを確認します。
  コードが破りうる行は新しい漏れになり、終了コードは 1 のままです。
- `sig/` 以下のファイルに `untyped` と書き、理由をコメントに残します。
  実行は成功し、そのような場所の数を表示します。

なくなったメソッド、名前が変わったメソッド、別のクラスに移ったメソッドは比較しません。
以前から型がなかった場所も対象外です。
`Array[String]` が `Array[untyped]` になるような変化は差分に表示しますが、失敗にはしません。
`void` は呼び出し元に値を渡さないため、失われても数えません。

sigfactory、ライブラリの型定義、Ruby のバージョンが変わっても、型が失われることがあります。
`Gemfile.lock`、`gems.locked`、`rbs_collection.lock.yaml`、`.ruby-version`、`.tool-versions` のどれかがマージベースと違い、型が失われていると、以前のコードを今の gem でもう一度型付けします。
そこでも `untyped` になる場所は別に表示し、失敗にはしません。
この処理には、初回の `sigfactory rbs` と同じくらいの時間がかかります。
どちらの側にも今のアプリを起動して得た facts を使うため、できれば gem の更新は別の変更に分けてください。

比較は、マージベースの `sig/sigfactory/` が正しいものとして進めます。
変更ごとにコミットしてください。
コードより古いままだと、前の変更で失われた型が自分の変更に表示されます。

### アプリを再起動する条件

アプリを再起動して facts を更新するのは、前回の生成以降に facts の入力ファイルが変更されたときだけです。
対象となるのは `db/schema.rb`（または `db/structure.sql`）、オートローダーが読み込む Ruby ファイル、`config/sigfactory.rb`、`config/application.rb`、`Gemfile.lock` です。

アプリ自身の RBS ファイル、`Steepfile`、`rbs_collection.lock.yaml` の変更では、アプリを起動せずに RBS だけを再生成します。
ただし、RBS ファイルに facts へまだ問い合わせていないクラス・メソッド・定数が新たに追加された場合は、実際のアプリに存在するか確認するためアプリを再起動します。
テストファイルなど、`Steepfile` の検査対象でありながらオートローダーが読み込まないファイルは実行のたびにソースコードから解析するため、変更してもアプリの再起動は不要です。

### 出力と管理範囲

`sig/sigfactory/` は sigfactory が管理します。
対応するクラスがなくなったファイルは自動的に削除され、変更がなければ 2 回目の実行では何も書き込みません。
アプリ自身の RBS ファイルに構文エラーがある場合は、ファイル名とパーサーのエラーを表示し、何も書き込まずに終了コード 1 で終了します。

### メソッドの本体から結果の型を書く

`config/sigfactory.rb` でオンにすると（`Sigfactory.infer_types = true`）、`sigfactory rbs` は型定義を生成して検査対象ファイルを型検査し、アプリ自身のメソッド本体やインスタンス変数への代入に型検査器が付けた型と、アプリのメソッド（gem では private メソッドと `new`）のすべての呼び出し元が渡す引数の型を反映して再検査します。
これを、型が変化しなくなるまで繰り返します。
12 回を過ぎたあとは、型が増えるだけの間に限って続けます。
型を付けたメソッド・変数・引数の件数と、繰り返した回数を 1 行で出力します。
推論結果は `.sigfactory/results.json` に保存されるため、入力が変わっていなければ再計算しません。
詳しくは [メソッドの本体から結果の型を書く](../signatures/README.ja.md#メソッドの本体から結果の型を書く) を参照してください。
そのあと、未解決のまま残った引数に [本体が必要とするメソッドの interface](../signatures/README.ja.md#本体が必要とするメソッドの-interface-を引数につける) を付けます。
そのために、同じファイルをさらに数回検査します。
インターフェースが付いた引数の数、[Active Record が受け取るクラス](../signatures/README.ja.md#active-record-が受け取るクラス) が付いた引数の数、[渡した先が受け取る型](../signatures/README.ja.md#渡した先が受け取る型) が付いた引数の数、どんな値でも受け入れる引数の数も併せて出力します。
メソッドがインスタンス変数に代入した引数についても、[変数を経由した読み取りを追跡します](../signatures/README.ja.md#インスタンス変数に入れた値)。

### ライブラリの型定義とキャッシュ

`sigfactory rbs` は `Steepfile` に記載されたライブラリの型定義を参照するため、`Steepfile` が必要です。

RBS コレクションを使わないターゲットでは、`Steepfile` に記載がなくても、起動したアプリから呼び出せる標準ライブラリの型定義（RBS 同梱のもの）を自動的に読み込みます。
対象は、`json` や `tmpdir` のようにアプリが読み込んだライブラリと、`bigdecimal` のように bundle に含まれる gem です。
ディスク上の `Steepfile` は変更せず、`sigfactory check` も同じライブラリを読み込みます。
これらのライブラリを宣言済みとしてアプリに問い合わせるため、コレクションがないアプリの初回実行時はアプリを 2 回起動します。
コレクションを使うターゲットでは、`rbs_collection.lock.yaml` が標準ライブラリを指定します。

ライブラリの RBS から読み取った宣言情報は `.sigfactory/cache/` にキャッシュされます。
キャッシュのキーには各 RBS ファイルのパスと内容を使うため、`rbs_collection.lock.yaml` の更新などでファイルが変わったときだけ再解析します。
パスにはマシン固有の場所が含まれるため、このディレクトリには専用の `.gitignore` を配置します。
scarp を使う `sigfactory check` は、一部の呼び出しについて Steep にも確認し、その結果も同じ場所に保存します。
シグネチャ、`Steepfile`、gem のバージョン、その呼び出し周辺のコードのいずれかが変わったときだけ再確認します。

## `sigfactory check [--json] [--frozen] [--no-baseline] [PATH ...]`

facts と RBS を最新の状態に更新してから、`Steepfile` を使って同一プロセス内で型検査を実行します。
エラーと警告を `path:line:column: [severity] message` 形式で出力し、最後に件数を標準エラー出力に表示します。
指摘が 0 件なら終了コード 0、1 件以上なら 1 で終了します。
`PATH` を指定すると、そのファイルだけを検査します。

### ほぼ確実と要確認

型チェッカーは、型だけでは否定できないことをすべて報告します。
その中には正しいコードも含まれます。
たとえば、型の上では `nil` かもしれないのに、その行が動くときには必ず値がある場合です。
そこで `check` は、ほぼ確実な指摘を種類ごとに先に表示し、残りを別の見出しの下に並べます。

```
Likely (1): a route to an action that its controller does not have. 329 graded in 6 real apps, none wrong.
config/routes.rb:2:0: [error] Type `::OrdersController` does not have method `edit`

Needs review (2): findings of these kinds can be wrong.
app/services/receipt.rb:4:24: [error] Type `(::Order | nil)` does not have method `total`
app/services/reminder.rb:4:51: [error] Type `(::Customer | nil)` does not have method `name`
```

「ほぼ確実」の根拠は件数で、証明ではありません。
8 つの Rails アプリで `check` を動かし、テスト以外の指摘を 1 件ずつ、周りのコードと一緒に読みました。
そのうち 4 つは、規則を作るときに使っていないアプリです。
どちらの 4 つでも誤報が 1 件もなかった種類だけを、ほぼ確実とします。
どこかのアプリで誤報が見つかれば、その種類は外します。
見つけたら報告してください。

| `likely` | 種類 | 判定した件数 | アプリ | 誤報 |
| --- | --- | --- | --- | --- |
| `missing_action` | ルートの行き先のアクションに、コントローラーのメソッドもテンプレートも `action_missing` もない。そのアドレスはエラーか 404 を返す。要らないアクションは `only:` か `except:` で外せる | 329 | 6 | 0 |
| `deprecated_method` | シグネチャが非推奨とするメソッドを呼んでいる | 4 | 3 | 0 |

329 件のうち 282 件は 1 つのアプリのものです。
4 件は少ないので、出力にも `(a small number)` と付きます。
コントローラーが `initialize` や `process` を自分で書いている場合や、アプリの設定にないフォルダのテンプレートを使う場合、そのルートは要確認に入ります。
Rails がそのまま応答することもあるからです。
非推奨の定数は要確認に入ります。
Ruby のシグネチャは `DateTime` を非推奨としますが、Rails の `DateTime.current` は正しいコードだからです。

要確認の指摘も読んでください。
カラム名の間違いなど、正当な指摘が多く含まれます。

- 終了コードは 2 つを区別しません。
  表示した指摘が 1 件でもあれば 1 です。
- `--json` では、各指摘に `likely` が付きます。
  値は表の語か `null` です。
  並びはファイルの順のままです。
- `test/` と `spec/` の指摘は数えていないので、いつも要確認に入ります。
- gem などの Rails アプリでないプロジェクトでは、これまでどおり 1 つの一覧で表示します。
  数えたのが Rails アプリの指摘だからです。

### ベースラインの扱い

`.sigfactory/baseline.json` がある場合、ベースラインに含まれる指摘を非表示にし、非表示にした件数を併記します（例: `3 diagnostics (84 in the baseline)`）。

- sigfactory が書き換えた指摘は、ベースラインに含まれず常に表示されます。
  ただし、レコードを保存する前の読み取り（kind は `unsaved_read`）はベースラインに入ります。
- 検査できなかったコード（後述）も常に表示されます。
  そのため `baseline` の直後でも `check` が指摘を出すことがあり、ベースラインに入れられない件数を併記します（例: `2 diagnostics (84 in the baseline; 2 cannot go in it)`）。
- 同じ指摘がベースラインの件数より多く発生した場合は、ファイル内で後ろに出現した分から表示します。
- ベースラインにある指摘が発生しなくなった、または件数が減った場合は、その件数と `run sigfactory baseline` を標準エラー出力に案内します（終了コードは失敗にしません）。
- `PATH` を指定した場合は、指定されたファイルの分だけをベースラインと比較します。

### 追加の検査項目

- **untyped なレシーバへの呼び出し（`Sigfactory::UntypedCall`）**
  ベースラインがある場合、Steep がレシーバを `untyped` と判定した呼び出しも警告として出力します（``path:line:column: [warning] Steep cannot check the call to `METHOD`: its receiver is untyped``）。
  こうした呼び出しはメソッド名も引数も Steep に検査されません。
  ベースラインにはファイルごと・メソッドごとの件数が記録されるため、新しいコードで未検査の呼び出しが気づかれずに増えるのを防げます。
  逆に型が付いて件数が減ると、ベースラインが古いことが分かります。
  集計対象は `steep stats` と同じく Steep が検査できないすべての呼び出しです（クエリ呼び出しだけに絞って理由を確認したい場合は `sigfactory unchecked` を使います）。
- **Steep が検査できなかったコード（`Sigfactory::NotChecked`、kind は `not_checked`）**
  `Steepfile` の設定にかかわらず常にエラーとして報告され、ベースラインには入りません。
  例外は[実行済みのマイグレーション](#実行済みのマイグレーション)だけで、一覧には出さず件数に含めます。
  Steep はこれらを hint として扱うか出力しないため、実際には検査されていないのに問題なしと見えるのを防ぐためです。
  構文エラーのあるファイル、誤った `@type` 注釈などで Steep が途中で検査を止めたファイル、Steep が内部エラーを起こしたノードが該当します。
  メッセージには実際に使われたチェッカー（`scarp` または `Steep`）の名前が出ます。
- **アプリ自身の RBS の誤り（`Sigfactory::FalseSignature`）**
  アプリ自身の RBS ファイルの宣言が起動したアプリの実態と食い違っている場合、RBS の該当箇所にエラーを出力します。
  検査内容の詳細は [アプリ自身の RBS の誤り](../diagnostics/README.ja.md#アプリ自身の-rbs-の誤り) を参照してください。
  kind を持たないため、書き換え対象外の指摘と同様にベースラインに記録でき、RBS を修正するとベースラインが古いと分かります。
  RBS ファイルのパスを指定すると、そのファイルの分だけを出力します。

### 実行済みのマイグレーション

`config/sigfactory.rb` に `Sigfactory.check_migrations_after = 20250101000000` と書くと、マイグレーションを番号で分けます。
`check` は、その番号より後のマイグレーションの指摘を一覧に出します。
その番号以前のものは、件数だけを標準エラー出力に表示します。

```
sigfactory: left out 15 diagnostics in migrations up to 20250101000000 (Sigfactory.check_migrations_after); name a migration to see its own
```

- 一覧から外した指摘は終了コードに影響しません。
  `--json` でも、この行は標準エラー出力に表示します。
- `sigfactory check db/migrate/20240101000000_add_notes.rb` のようにファイルを指定すると、番号に関係なくそのファイルの指摘を表示します。
  `PATH` にディレクトリを指定した場合は、番号で分けたままです。
- 一覧から外した指摘はベースラインに入りません。
  この行を追加したり番号を変えたりしたら、`sigfactory baseline` を実行してください。
  実行しないと、なくなった項目のために `--frozen` が終了コード 2 で終わります。
- sigfactory は番号を設定ファイルのテキストから読み取るため、ファイルのトップレベルに数値で書く必要があります。
- 判断に使うのは番号だけです。
  別のブランチから小さい番号のマイグレーションが後で入ると、古いものとして数えます。
  その場合は、新しい番号を付け直すか、ファイルを指定して検査してください。
- `002_add_jobs.rb` のような連番は、20250101000000 のような日時の番号とは比べません。
  同じディレクトリに日時の番号のマイグレーションもある場合を除き、指摘を一覧に出します。
  設定した番号自体が連番の場合は、すべてのディレクトリに適用します。
- マイグレーションとみなすのは、名前に番号が付いていて、ファイル名と同じ名前のクラスが `ActiveRecord::Migration` を継承するファイルです。
  `db/schema.rb` やシードなど、`db/` のほかのファイルは常に検査します。
  マイグレーションのテストと、アプリ独自の基底クラスを継承するマイグレーションも常に検査します。
- 型検査器は古いマイグレーションも読み込むため、sigfactory が書く型は番号によって変わりません。

番号を設定していないアプリでマイグレーションの指摘を表示したときは、設定方法を案内します。

### 最後の行の読み方

`check` は最後に、アプリのコードの値についてどれだけ型が分かっているかを標準エラー出力に表示します。

```
0 diagnostics
sigfactory: types of 153 places: 42 class or value, 0 interface, 9 void, 102 untyped; calls on an untyped value are not checked (sigfactory untyped lists why it has no type)
```

1 か所は、メソッドの戻り値、引数、インスタンス変数のどれか 1 つです。
それぞれ意味が違うので、件数は合計せずに分けて表示します。

- **class or value**
  クラス、`nil`、リテラルのいずれかまで分かっていて、その値への呼び出しを検査します。
  要素の型が分からない配列や、どんな値でも受け取れると分かった引数（`top`）もここに数えます。
- **interface**
  クラスは分からず、[その値に必要なメソッド](../signatures/README.ja.md)だけが分かっています。
- **void**
  戻り値を使う呼び出し元がありません。
- **untyped**
  何も分かっていないため、その値への呼び出しでメソッド名を間違えていても見分けられません。
  RBS に `_May_need_title | untyped` とあれば、コードがその値の `title` を呼ぶ場合があるという手がかりです。
  検査では `untyped` と同じ扱いなのでここに数え、`102 untyped (12 with a hint)` のように手がかりのある件数を添えます。
  sigfactory はまだこの形を書かないため、今のところ該当するのは自分で書いた RBS だけです。

数えるのは `app/`、`lib/`、アプリが autoload するその他のディレクトリのコードです。
型は `sig/` 配下から読み、自分で書いた RBS も含みます。
[ダッシュボード](https://meganemura.github.io/sigfactory/ja/) と同じ数え方です。
`PATH` を指定すると、そのファイルだけを数えます。
この行は終了コードを変えません。
`sigfactory rbs`、`baseline`、`init` も同じ行を表示し、`sigfactory stats` は戻り値・引数・インスタンス変数ごとの内訳を表示します。
`check --json` が出力するのは指摘だけなので、プログラムからは `sigfactory stats --json` の `types` を読んでください。

### check が置いている前提

レコードが保存される前に Rails が実行しないモデルのメソッドは、保存済みレコードのコードとして検査します（[保存済みレコードの前提](../rules/README.ja.md#保存済みレコードの前提) を参照）。
ただし、アプリがそのメソッドを `new` したレコードで呼ばないことは保証できません。
そこで `check` は、この前提のもとで通した読み取りの件数を、指摘の件数のあとに標準エラー出力へ表示します。
例: `sigfactory: took 36 reads as reads of a saved record; sigfactory assumed lists them`

- この行は終了コードを変えません。
  これらの読み取りはベースラインにも入りません。
- この件数を調べるために型検査をもう 1 回実行します。
  2 回目は、こうしたメソッドをすべて保存前に実行されるコードとして検査します。
- `--json` のときは、この行も 2 回目の検査も出力・実行されません。

### オプション

- `--no-baseline`
  すべての指摘を表示します。
  ただし、`untyped` なレシーバへの呼び出しは導入直後のアプリに何百件もあるため除外します。
- `--json`
  テキスト出力と同じ指摘を 1 件ずつ JSON オブジェクトで出力します。
  `path`、`line`、`column`、`severity`、`id`、`message`、[`likely`](#ほぼ確実と要確認) を含み、sigfactory が書き換えた指摘には `model`、`kind`（`missing_column`、`missing_association`、`wrong_type`、`unsaved_read` のいずれか）、`name`、`suggestion` も付きます。
  Steep が検査できなかったコードは `kind` が `"not_checked"` になります。
- `--frozen`
  CI 向けのオプションです。
  ジョブには [`SIGFACTORY_ALLOW_BOOT=1`](#sigfactory-allow-と-sigfactory-disallow) を設定してください。
  コミット済みの `sig/sigfactory/` を `sigfactory rbs` が書くはずのものと比べ、シグネチャのファイルは書き換えません。
  違うファイルがあれば、最初の 1 つと、実行した Ruby と `RAILS_ENV` を表示して終了コード 2 で終了します（例: `sigfactory: sig/sigfactory/order.rbs is not what sigfactory rbs writes here (Ruby 4.0, RAILS_ENV development); run sigfactory rbs and commit sig/sigfactory/`）。
  さらに、ベースラインにすでに解消された指摘が残っている場合も終了コード 2 で終了するため、ベースラインが減る方向にしか進まないことを保証できます。
  facts がないか古いときはアプリを読み直すので、CI にはアプリの起動に要るものが必要です。
  CI の Ruby のマイナーバージョンと `RAILS_ENV` は、`sigfactory rbs` を実行する環境と同じにしてください。
  `RAILS_ENV=test` ではルートや gem が変わり、シグネチャも変わるからです。
  `sig/sigfactory/` と `.sigfactory/baseline.json` をコミットして使います。

## `sigfactory baseline`

型検査を実行し、`.sigfactory/baseline.json` を書き出します。
書き換え対象外の指摘、レコードを保存する前の読み取り、`untyped` な呼び出しを、パス・ID・メッセージ・出現回数で記録します。
行番号は記録しないため、指摘の箇所より上を編集してもベースラインから外れません。

ベースラインに入らない指摘（sigfactory が書き換えたそのほかの指摘）と件数は、次回の `sigfactory check` と同様に表示されます。
変更がなければ 2 回目の実行では何も書き込みません。
旧バージョンの sigfactory が書いたベースライン（`untyped` 呼び出しを含まない形式 1）は読み込めないため、`sigfactory baseline` を再実行してください。
`Steepfile` が `sig/sigfactory` を読み込んでいない場合は、何も書き込まず終了コード 2 で終了します。

## `sigfactory unchecked [--json] [PATH ...]`

sigfactory が検査できなかったクエリ呼び出しと、その理由を確実に言える範囲で一覧表示します。

`Steepfile` の検査対象ファイルから、Active Record 固有のクエリメソッド（`where`、`find_by`、`pluck`、`order`、`includes` など、`lib/sigfactory/registry.rb` で一般的な Ruby のメソッド名とされていないもの）を引数 1 つ以上で呼び出している箇所を調べます。

- Steep 上でレシーバがモデル、リレーション、関連プロキシの型になっていれば検査済みとみなします。
- レシーバが `untyped` の場合は、`path:line:column: METHOD is not checked: RECEIVER is untyped` の形式で出力します。
  構文と Steep の情報から特定できる場合は、レシーバの正体（型宣言のないインスタンス変数、型のないメソッドやスケルトンしかないメソッドの引数、ローカル変数、メソッドの戻り値）も続けて表示します。
- その他の型のレシーバへの呼び出しはモデルへのクエリではないため出力しません。
- `untyped` なレシーバに対するメソッドチェーンは、起点まで遡って表示します。

標準エラー出力に検査できた件数（例: `checked 10 of 12 query calls`）を出力し、終了コード 0 で終了します。
`--json` を付けると 1 呼び出しにつき 1 オブジェクトを出力し、`path`、`line`、`column`、`method`、`receiver`、`kind`、`name`、`owner` に加えて、該当する場合は後述の `calls` と `models` を含みます。

### 候補モデルの提示

チェーンの起点が引数・ローカル変数・インスタンス変数の場合、その変数に対して直接呼ばれているメソッドをすべて持つモデルも併せて提示します。
引数とローカル変数はそのメソッド内、インスタンス変数は同じファイル内の同クラスのインスタンスメソッド内（テストでは `test`、`setup`、`teardown` ブロックも含む）の呼び出しを対象にします。

モデルが持つメソッドとして扱うのは、facts に記録されている属性・エイリアス・関連（Rails が生成するメソッドを含む）、enum の `x?`/`x!`、アクセサ、およびモデル・スーパークラス・include されたモジュールが定義するか Rails が生成する public インスタンスメソッドです。
サンプルアプリでは次のように出力されます。

```
test/support/receipt_printer.rb:6:64: where is not checked: customer.orders is untyped; customer is a parameter of ReceiptPrinter#heading, and sigfactory's skeleton leaves it untyped; Customer is the only model that answers email and orders
test/support/receipt_printer.rb:8:38: where is not checked: order.line_items is untyped; order is a parameter of ReceiptPrinter#lines, and sigfactory's skeleton leaves it untyped; LineItem and Order answer line_items and total
```

`LineItem` が `total` を持つのは、`delegate_missing_to` で注文（`Order`）に委譲しているためです。
一致するモデルが 0 件または 4 件以上の場合、変数に 2 回以上代入されている場合（引数の再代入を含む）、レコードにはない `order` のようなクエリメソッドを呼んでいる場合（クラスまたはリレーションを保持しているため）は候補を提示しません。
また、`save` のように Active Record がすべてのモデルに提供するメソッドは各モデルの facts に含まれないため、それが呼ばれている場合も候補は出しません。
ポリモーフィック関連への `delegate_missing_to` や独自の `method_missing` で委譲先を特定できないモデルも、facts に記録されたメソッドだけを対象にします。

これはモデルに関する参考情報であり、型推論ではありません。
実際には同じメソッドを持つ別のオブジェクトが渡される可能性もあるため、sigfactory はここから RBS を自動生成しません。
呼び出しを検査対象にするには、`sig/` 配下のアプリ自身の RBS ファイルに `def heading: (Customer customer) -> String` のように型を宣言してください。
`--json` ではメソッド名が `calls`、候補モデルが `models` に入ります。

## `sigfactory untyped [--all] [--json]`

sigfactory が `untyped` のまま残した箇所、その理由、アプリ側でできる対処をクラス・モジュールごとに一覧表示します。
同じ理由が 4 項目以上に当てはまる場合は、最初の項目の位置に 1 度だけ、3 項目の名前と全体の件数を付けて表示します。
`--all` を付けると 1 項目ずつ表示します。
`--json` を付けると 1 項目につき 1 オブジェクトを出力し、`owner`、`subject`、`reason`、`fix` を含みます。

interface だけが付き、クラスが決まらない引数は `untyped` ではありません。
アプリの `untyped` の項目の後に、interface 名とクラスが決まらない理由を 1 行ずつ表示します。

```
Greeting parameter person of method heading has an interface alone, ::Sigfactory::_Needs_name, since its class is not known: the value passed at app/models/greeting.rb:10 is untyped
```

`--json` ではこれらを最後に、`owner`、`subject`、`interface`、`reason` を持つオブジェクトとして出力します。

## `sigfactory assumed [--json] [PATH ...]`

`check` が前提を置いて通した箇所を一覧表示します。
検証できないまま通した箇所の一覧であり、エラーではありません。

最初に、sigfactory に同梱されているライブラリメソッドの型について、各型が置いている前提を 1 行に 1 件ずつ表示します（[確かめた型を持つライブラリのメソッド](../signatures/README.ja.md#確かめた型を持つライブラリのメソッド) を参照）。

```
Rails.application: The application installed at boot stays the instance of the class found in the application file.
Rails.application: library values: no code replaces a value that a library holds in a way that hides the name of what it writes, such as a method name, a variable name, or a string of code that is put together at run time or handed on to the file that writes it, or a class reached without its constant
```

アプリで成り立たない前提があれば、`config/sigfactory.rb` に `Sigfactory.does_not_hold "..."` として書き写してください。
その前提に依存する型は `untyped` のままになります。
`library values` で始まる文は、多くの型が共有する [ライブラリが持つ値についての前提](../signatures/README.ja.md#ライブラリが持つ値についての前提) です。
`grep` でまとめて検索できます。

次に、レコードの読み取りを表示します。
レコードが保存される前に Rails が実行しないモデルのメソッドは、保存済みレコードのコードとして検査するため、その中では `NOT NULL` カラムを `nil` にならないものとして扱います（[保存済みレコードの前提](../rules/README.ja.md#保存済みレコードの前提) を参照）。
しかし、どのメソッドも `new` したレコードから呼び出すことができます。
`assumed` は、その場合に `nil` になり得る読み取りを 1 件ずつ表示します。

```
app/models/story.rb:88:11: Story#score can be nil if gone? runs before the record is saved. nil has no method <.
```

- 型検査を 2 回実行します。
  1 回目は `check` と同じ条件で、2 回目は対象メソッドをすべて保存前に実行されるコードとして検査します。
  2 回目だけに出る指摘のうち、対象メソッド内にあるものを表示します。
- カラムや関連を読んだ値への呼び出しがエラーになる場合は、上のようにモデルの用語で表示します。
  その値を引数に渡した場合などは、Steep の出力をそのまま表示します。
- 対象となるメソッドは、`check` が保存前のコードとして扱えるものと同じです。
  モデル自身のクラス本体に書かれた `def` のうち、本体が次の行から始まるものです。
  concern や親クラスのコード、および `def name = ...` 形式の定義は一覧に含まれません。
- `PATH` を指定すると、そのファイルの分だけを表示します。

標準エラー出力に件数（例: `54 assumptions of the types sigfactory ships` と `36 reads taken as reads of a saved record`）を表示し、終了コード 0 で終了します。
`--json` を付けると 1 件につき 1 オブジェクトを出力します。
型の前提のオブジェクトは `method` と `assumed` を持ちます。
読み取りのフィールドは `check` の指摘と同じで、モデルの用語で表示するものの kind は `unsaved_read` です。

モデルのメソッドを保存前のレコードから呼ぶコードを書く前や、検査がこの前提にどれだけ依存しているかを知りたいときに確認してください。
安全にするには、その箇所で `nil` チェックを入れます。

## `sigfactory stats [--json] [--frozen] [--evidence PATH] [PATH ...]`

検査対象ファイルについて、値のカバレッジ、型の内訳、型カバレッジ、呼び出しカバレッジ、検証カバレッジを件数・分母・割合・対象範囲とともに表示します。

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

- **値のカバレッジ（Value coverage）**
  コードの中で値を作る・読む・受け取るすべての箇所のうち、型が付いている割合です。
  呼び出し、ローカル変数・インスタンス変数・定数の読み取り、引数などを数えます。
  [中心となる 3 つの数字](../metrics.md#the-three-central-numbers) の 1 つ目です。
  数える箇所は [scarp](https://github.com/meganemura/scarp/blob/main/docs/coverage.md) がコードの文面だけから決めるので、型検査器が読み飛ばしたコードも数に入ります。
  - 割合に入るのは `typed` だけです。
    `interface` は `_ToStr` や `Array[_Reads]` のようにインターフェースの名前を含み、メソッドだけが分かっていてクラスが分からない型（`Order & _Reads` は `Order` と分かるので `typed`）、`partial` は `Array[untyped]` のように中に `untyped` を含む型、`unchecked` は型検査器が型を持たない箇所です。
    間違った型も `typed` に数えます。
    型引数と型エイリアスは名前のまま `typed` に数え、エイリアスの中身が `untyped` でも変わりません。
    割合は切り捨てで表示します。
  - リテラルと、型検査器が知っているクラスの名前は、文面だけで何か分かるので、割合に入れず別に表示します。
    内訳の下の行に、クラス名を入れた割合と、定数をすべて除いた割合を表示します。
  - 対象のファイルは「型の内訳」と同じです。
    読めなかったファイルは名前を表示します。
    テンプレートは数えず、その数だけを表示します。
    型検査器が読むのはテンプレートから変換した Ruby で、誰も書いていないコードを含むためです。
  - scarp 0.4.11 以降が必要で、Steep で検査しているときは `N/A` になります。
    scarp をもう 1 回実行します。
    `--json` では `value_coverage` に入ります。
- **型の内訳（Types）**
  宣言だけを、何回使われていても 1 回ずつ数えます。
  アプリのコードの戻り値・引数・インスタンス変数について、どこまで型が分かっているかを表示します。
  数え方は [`check` の最後の行](#最後の行の読み方) と同じです。
  `--json` では `types` に全体の `class_or_value`、`interface`、`void`、`untyped`、`total` が入り、`results`、`parameters`、`instance_variables` にそれぞれの内訳が入ります。
- **型カバレッジ（Type coverage）**
  検査対象ファイルで定義されたアプリ自身のメソッドを対象に、`methods_typed / methods` を集計します（`docs/metrics.md` と同じ定義です）。
  RBS シグネチャのオーバーロードに `untyped` 以外の戻り値型が 1 つ以上あるメソッドを型ありとして数えます。
  `untyped` のスケルトンや戻り値型が `untyped` のままの部分シグネチャは分母に含まれ、型なしとして扱われます。
- **呼び出しカバレッジ（Call coverage）**
  検査対象ファイル全体の `typed`、`untyped`、`error` 呼び出しを合算し、`typed / all` を算出します（Steep 2.2 の `steep stats --format=csv` と一致します）。
  ファイルごとの割合を平均することはありません。
  型検査できなかったファイルがある場合は、不完全な実行として表示します。
- **検証カバレッジ（Verified coverage）**
  `verified-methods.json`（format 1、既定は `.sigfactory/verified-methods.json`、`--evidence PATH` で指定可）を読み込み、スケルトンを含む生成済み全メソッドに対する検証済みメソッドの割合 `verified / generated` を表示します。
  証跡は現在のアプリ名および git リビジョンと一致する必要があり、未生成・未完了・古い証跡の場合は理由とともに `N/A`（`--json` では `null`）を表示します。
  RBS から検証済みと推測することはなく、最初の 2 つの指標は Lean なしで利用できます。
- **0 と計測不可の区別**
  計測結果が 0 の場合は `0.00%`（`--json` では `0.0`）を表示します。
  分母が 0 または計測できない場合は、理由とともに `N/A`（`--json` では `null`）を表示します。
- **オプション**
  `--json` は CI 向けに JSON オブジェクトを出力します。
  `--frozen` は `check --frozen` と同じく、コミット済みのシグネチャが今のアプリと合うかを確かめ、書き換えません。
  `PATH` を渡すと、値のカバレッジ、型カバレッジ、呼び出しカバレッジの対象をそのファイルに絞ります。

## `sigfactory templates DIR` と `sigfactory checked DIR`

型検査器がアプリのファイルの代わりに読み込む本文を `DIR` に書き出します。
メソッドのリネームツールが、型検査器がファイルをそのまま読まない箇所でも呼び出し先のメソッドを把握できるようにするためのコマンドです。
`DIR` 内のパスは、アプリのルートからの相対パスでファイルを指します。

- `templates.json`: `{"version": 1, "templates": [...], "forwards": {...}, "noted": [...], "apart": {...}}`。
  各テンプレートには `path` と `handler` があり、ハンドラが生成した Ruby ファイル `compiled`（`<path>.rb`）か、描画なしでは Ruby に変換できなかった理由 `reason` のいずれかが入ります。
  `forwards` は、`helper_method` によってビュークラスが代理で宣言するメソッドと、実際の定義元のメソッドとの対応表です。
- コンパイルしたテンプレートごとに Ruby ファイルが 1 つ生成されます。
  N 行目はテンプレートの N 行目に対応します。
  1 行目では、テンプレート自身の 1 行目の前でビューのクラスとメソッドを開きます。
  最終行のあとに、閉じる行が 1 行追加されます。
- `noted` は、型検査器が注釈を補って読み込むアプリの Ruby ファイルの一覧です。
  `path` は元ファイル、`text` は `DIR` 内の注釈付き本文（`noted/<path>`）、`original` は sigfactory が読み込んだ時点の元ファイルの SHA-256、`digest` は本文の SHA-256 です。
  注釈は行末のコメント（`@type self`、`@implements`、`@type var`、`@type ivar`）として補われるため、元ファイルの行・列とコード自体はそのまま保たれます。
  `def x = value` 内に注釈が必要な場合は、`def x ; value` と書き換えたうえで `end;` を次の行の空白に配置します。
  元ファイルに直接型検査器をかけるツールはこれらの注釈を読めないため、注釈があって初めて解決できる呼び出しが見えなくなります。
  出力された本文は、元ファイルの SHA-256 が `original` と一致しているあいだだけ使ってください。
  nil に対して呼ぶと例外になる呼び出しを含むファイルも、注釈が不要なら元の本文のまま一覧に入ります。
- `apart` は、レシーバの型がわからなくても、アプリのコントローラのインスタンスメソッドには届かない呼び出しの一覧です。
  これにより、`@hat.update` のような呼び出しがアクション `update` のリネームを妨げなくなります。
  `read` は、一覧の作成時に読んだ各ファイルの SHA-256 です。
  `rows` の各行には、対象のコントローラと、コントローラだけが取り込むモジュール（`owners`）、メソッド名とパスごとの呼び出しの行番号と 0 から数えた列番号（`calls`）、前提とする文（`assumes`）が入ります。
  前提は、gem がコントローラを別の名前でアプリに渡さないことと、[本体から導いた型](#sigfactory-assumed---json-path-)が置いている、プロジェクトの外のコードについての 2 つの前提です。
  `create_table` などのブロックが受け取る表の定義は、コントローラではないものとして扱います。
  証明ではないため、この一覧を使うツールは前提の文を表示する必要があります。
  アプリ自身がコントローラを他へ渡す場合や、`Marshal.load` のようにデータから任意のオブジェクトを作れる場合は、一覧が空になります。
  `rows` と並ぶ `within` は、`comment.commentable.title` のように、polymorphic な `belongs_to` が返す値への呼び出しの一覧です。
  型検査器はこの値に型を付けません。
  各行には、`calls` と `assumes` のほかに `classes` が入ります。
  そこに来る値は、nil か、`classes` のクラスまたはその下のクラスのオブジェクトだけです。
  そのため、こうした呼び出しが届くのは、アプリのモデルが応答するメソッドに限られます。
  モデルの `delegate :title, to: :commentable` のような行が関連へ渡す名前も、同じ種類の呼び出しとして、シンボルの位置で入ります。
  アプリのコードが関連に別のオブジェクトを入れうる場合や、モデルでないクラスが `polymorphic_name` に応答する場合は、一覧が空になります。
  レコードのクラスを自分のクラスとして答えるプレゼンターのように、レコードの代わりに振る舞うクラスをアプリのコードが定義したり使ったりする場合も空になります。
  どちらの一覧も、`read` が示すファイルのままであるあいだだけ成り立ちます。
  本文が違うファイルや、`read` にない Ruby ファイルを見つけたツールは、一覧を使わないでください。
- `calls.json`: `{"version": 1, "files": [...]}`。
  `check` と同じシグネチャを用いて、型検査器がコンパイル済みファイルと注釈付き本文から検出した呼び出しの一覧です。
  各呼び出しには位置と種類が記録され、型が付いた呼び出しには解決先の宣言が含まれます。
  nil かもしれない値への呼び出し（`Order.find_by(note: "gift").customer`）とその後ろの呼び出しは、型が付かなくても、nil にそのメソッドを与えるものがなければ `past_nil` を持ちます。
  `past_nil` は、nil ならそこで例外になるとしたときに型検査器が出す同じ項目です。
  nil 自身が受け取りうる呼び出しには `raises_on_nil` も付きます。
  これは新しい名前の確認ではありません。
  メソッドをリネームするツールは、nil が新しい名前に応答しないことと、例外が持つ名前を読むコードがないことを自分で確かめる必要があります。
  `Steepfile` の検査対象外ファイルの status は `unread` になります。

`check` と同様に毎回アプリを読み直し、出力ディレクトリ全体を書き直します。
リネームツールはファイルを書き換えたあとにこのコマンドを再実行し、前後の呼び出しを比較します。
このコマンドが出力したもの以外のファイルを含むディレクトリや、アプリのルートディレクトリには書き込みません。
`templates` は `check_templates` のオン・オフにかかわらずコンパイル済みテンプレートを書き出します。
`checked` は `check` と同様に、`check_templates` がオンのときだけ書き出します。



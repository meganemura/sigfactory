# 生成される型定義と Rails の機能別対応

[sigfactory](../../README.ja.md)

## アプリ自身のクラス

### 基本のスケルトン

sigfactory は、アプリのオートローダーがアプリのルート配下から読み込むすべてのクラスとモジュールに対して、RBS のスケルトンを生成します。
スケルトンには、スーパークラス、`include`・`prepend`・`extend` で組み込むモジュール、定数、アプリ内のファイルで定義されたメソッドが含まれます。
メソッドの可視性と引数は Ruby から取得したとおりに出力します。
引数と戻り値はすべて `untyped`、`initialize` の戻り値は `void` となり、どのメソッドも省略可能なブロックを受け取ります。
引数の数が合わない呼び出し、受け取らないキーワード引数、存在しないメソッドの呼び出しはエラーになりますが、それ以外はエラーになりません。

Action Cable のチャネルでは、コネクションの識別子（`identified_by :current_user` の `current_user` など）も `untyped` として宣言します。
Action Cable はクライアントが購読した時点で初めてチャネルにそれらのメソッドを定義するためです。

```rbs
# sig/sigfactory/shipping_quote.rbs
class ::ShippingQuote
  RATES: untyped
  def carrier: () ?{ (?) -> untyped } -> untyped
  def initialize: (untyped parcel, ?untyped carrier, ?express: untyped) ?{ (?) -> untyped } -> void
  private def rate: (untyped zone) ?{ (?) -> untyped } -> untyped
  def self.cheapest: (untyped parcel, ?untyped carriers) ?{ (?) -> untyped } -> untyped
end
```

ここでいうアプリ自身のコードとは、オートローダーがアプリのルート配下（`vendor/` や gem のインストール先を除く）から読み込むファイルです。
オートロードされるファイルはすべて facts の入力になります。
テスト、イニシャライザ、手動で `require` するファイルはオートロードされないため、起動したアプリからは取得されません。

### `Data`・`Struct` とジェネリックなスーパークラス

- `Data` クラスには、各メンバーのリーダーと、`initialize` が許す位置引数・キーワード引数両方の `new` と `[]` を生成します。
- `Struct` クラスには、各メンバーのライターと、`keyword_init` の設定に応じた `new` も生成します。
- `KeyError` のように RBS でジェネリックとして定義されているスーパークラスには、型引数にすべて `untyped` を渡します。
- モジュールを `prepend` しているクラスには、RBS でも `prepend` を出力します。

### モジュール、Concern、ライブラリへのミックスイン

- **共通スーパークラスの self 型**
  複数のクラスから `include` されるモジュールには、それらのクラスに共通する最も近いスーパークラスを self 型として設定します。
  `ActiveSupport::Concern` を `extend` するモジュールでは、`included` ブロック（`prepend` される場合は `prepended` ブロックも）がそのクラスを self として検査されます。
- **モデルの Concern**
  1 つのモデルだけから `include` されるモジュールには、self 型に `<Model>::_Record` も加わります。
  このインターフェースにはカラムや関連などのレコードメソッドに加え、モデルや他のモジュールが定義し sigfactory が `untyped` として出力する public メソッドも含まれるため、Concern 内から呼び出せます。
  そういうモジュールがないモデルは、レコードメソッドをモデル自身に宣言し、`_Record` を持ちません。
  呼び出しがクラスの宣言に直接届くため、リファクタリングツールがたどれます。
  そういうモジュールがあるモデルでも、`_Record` に残すのはモジュールの本文が呼べるものだけで、ほかはモデル自身に宣言します。
  `included` ブロックではモデル自身が self になるため、そこで定義したスコープからクエリメソッドを呼べます。
  モジュールの他のメソッドでもモデルが self になるため、モデルの private メソッドも呼び出せます。
  複数のモデルだけから `include` されるモジュールでは、すべてのモデルで定義が一致するレコードメソッド（共通の関連など）を `<Module>::_Shared` にまとめて self 型に加え、`self.class` でもクラスメソッドを呼べるようにします。
- **interface の背後にあるクラス**
  interface は構造的な型なので、interface 経由の呼び出しをたどるツール（メソッド名変更など）は、そのメソッドを持つあらゆるオブジェクトがレシーバになり得ると考えるしかありません。
  `<Module>::_Shared` を持つモジュールは、それを `include` したモデルのいずれかの上で動きます。
  起動したアプリから、そのモデル群だけがモジュールを組み込んでいると確認できたときは、`sigfactory check` がモジュールの各 `def` の `self` をそれらのユニオン型として扱います（`def` 行の末尾に `# @type self: ::Coupon | ::Customer` を補うため、行番号はずれません）。
  そこでの呼び出しは、各モデル自身のメソッドに解決されます。
  シグネチャだけでアプリのコードを読むツールにはこの注釈が見えないため、interface 側にもモデル一覧を `%a{implemented_by: ::Coupon, ::Customer}` という注釈で書き出します。
  レコード保存前の型 `<Model>::_Unsaved` には自身のクラスがないため、背後にあるクラスを同じ注釈 `%a{implemented_by: ::Order}` で書き出します。
  いずれの場合も、レシーバは書き出したクラスまたはそのサブクラスのオブジェクトに限られます。
  一覧は厳密に確定できるときだけ書き出し、ライブラリのクラスにもモジュールが組み込まれているときはどちらも書き出しません。
  どちらも、保存済みレコードやモデル自身のコードに対する検査は変えません。
- **ライブラリクラスへのミックスイン**
  `ActiveSupport.on_load(:active_record) { include M }` や `ActiveStorage::Attachment.include M`、`prepend` のように、アプリがライブラリの 1 つのクラスに組み込むモジュールでは、メソッドと `included` ブロックが組み込み先のクラスを self として検査されます。
  `ActiveRecord::Base.singleton_class.prepend M` のように 1 つのクラスを `extend` するモジュールでは、メソッドがそのクラス自身を self とします。
  イニシャライザが Active Storage のコントローラ群に `include` するモジュールのように、ソースのみに存在し複数のライブラリクラスに組み込まれるモジュールには、共通する最も近いスーパークラスを self 型にします。
- **ライブラリクラスへのメソッド追加**
  `ActiveSupport.on_load(:active_storage_blob) { def accessible_to?(user) ... }` のようにアプリのファイルがライブラリクラスに定義したメソッドは、既存の型定義がなければ `untyped` として宣言します。
  同様に、`ActiveSupport::CurrentAttributes` の `set` のようにライブラリ自身が定義する public メソッドも、そのクラスや組み込まれたモジュール・インターフェース・祖先に型定義がなければ `untyped` として宣言します（C 実装のメソッド、標準ライブラリのメソッド、`new` は RBS に任せます）。
  追加されたメソッド数は `sigfactory untyped` でクラスごとに確認できます。
- **名前空間**
  ディレクトリのみで構成される名前空間はモジュールとして扱います。
  アプリが `lib/active_search/` のように gem の名前空間を開いている場合、その名前空間は gem のメソッドを保持し、配下の gem のクラスやモジュールはアプリのファイルがメソッドを定義していない限り外部ライブラリとして読み取ります。

### ビューヘルパー

Rails がビューに組み込むヘルパーモジュールには、`ActionView::Base` とルートヘルパーを self 型に設定します。
さらに、そのモジュールを組み込むすべてのビューで利用できる他のアプリ内ヘルパーの public メソッド、型定義のない gem のヘルパー（`turbo_frame_tag` など）、`helper_method` のメソッドを `<Helper>::_View` インターフェースとして self 型に含めるため、ヘルパー同士を呼び出せます。
対象となるビューはアプリ自身のコントローラとメーラーに限られます（Rails は gem のコントローラにもアプリのヘルパーを組み込みますが、gem のテンプレートはそれらを呼び出さないためです）。

### 型定義のない gem のクラスとモジュール

アプリのコードが、読み込み済みのどの RBS にも宣言されていないクラスやモジュール（RBS コレクションにない gem など）を継承・`include`・`extend` している場合、sigfactory は起動したアプリからそのスケルトンも生成します。
メソッドは Ruby から取得した引数のまま出力し、スーパークラスやミックスインも分かる範囲で反映します。

名前解決に必要な外側の名前空間や、`Resque.enqueue`・`rescue SQLite3::Exception` のようにコード中で直接参照されている定数についても同様に生成します。
sigfactory は検査対象ファイル内で未解決の定数を収集し、それぞれの記述位置での解決先を起動したアプリに問い合わせます。
対象となったクラスやモジュールは、元の gem 名とともに `sigfactory untyped` で確認できます。

`Net::HTTP` のように RBS に型定義が同梱されている標準ライブラリのクラスにはスケルトンを生成せず、`sigfactory untyped` で `Steepfile` に `library "net-http"` を追加するよう案内します。
検査対象ファイルが新しい定数を参照し始めた場合は、自動的にアプリを再起動して facts を更新します。
なお、この機能は RBS コレクションがインストール済みの場合にのみ動作します（未インストール状態ではどのクラスに型定義があるか判別できないためです）。

### 確かめた型を持つライブラリのメソッド

読み込み済みの RBS に宣言がないことのあるライブラリメソッドについて、sigfactory はいくつかの型を、検証済みのメソッド本体とともに同梱しています。
現在は `ActionController::StrongParameters#params` が `() -> ::ActionController::Parameters`、コントローラの `flash` が `() -> ::ActionDispatch::Flash::FlashHash`、`session` が `() -> (::ActionDispatch::Request::Session | ::Rack::Session::Abstract::SessionHash)`、`ActionController::Metal#request` が `() -> ::ActionDispatch::Request`、`ActionController::Metal#response` が `() -> ::ActionDispatch::Response`、`ActiveModel::Validations#errors` が `() -> ::ActiveModel::Errors` です。
セッションはリクエストの `Session` またはコントローラテストの `ActionController::TestSession` であり、後者は `SessionHash` のサブクラスです。
`ActionDispatch::TestProcess` と `ActionView::Helpers::ControllerHelper` の `flash` と `session` にも同じ型を付けます。
テストではこれら 2 つがコントローラより先にメソッド解決されるためです。
起動したアプリからは、そのメソッドがどの本体を持っているかと、クラスが実際にその本体でメソッドを実行するかを照合します。
両方が成り立つときだけ、スケルトンにその型を出力します。
そうでなければメソッドは `untyped` のままにし、`sigfactory untyped` に不一致の理由を表示します。
本体が異なる場合は sigfactory を更新し、アプリや gem のモジュールが先にメソッドを上書きしている場合はアプリ自身の RBS ファイルで宣言してください。
RBS コレクションがそのメソッドを宣言しているアプリでは、コレクションの型をそのまま使います。

`request` と `response` は `@_request` と `@_response` を読む Ruby 標準のアクセサで、Action Pack がリクエストを振り分ける際に代入します。
型はそこに代入された値の型に基づくため、起動したアプリでそのメソッドが今も同じアクセサであり、かつ検査対象のどのファイルもそのインスタンス変数に書き込んでいないとき（`=`、`||=`、名前をリテラルで渡す `instance_variable_set`）だけ型を出力します。
渡された値をそこに書き込む Action Pack の公開メソッドを、どのファイルも呼んでいないことも条件です。
`request` では `set_request!`、`request=`、`dispatch`、`response` では `set_response!`、`response=`、`dispatch` です（直接呼び出しに加え、名前をリテラルで渡す `send`、`public_send`、`__send__`、`method` を含みます）。
コントローラとビューの `flash` と `session` はコントローラの `request` を参照するため、書き込みや呼び出しによって `request` が `untyped` になる場合は、これらも `untyped` になります。
`errors` は値を `@errors` に保持するため、検査対象ファイルが同様の方法で `@errors` に書き込んでいる場合は `untyped` になります。
ただし、クラス本体や `def` 内で `self` に書き込む値が、その変数を参照するライブラリ側のクラスやモジュールのオブジェクトに届かない場合は対象外とします。
届かないと判断するのは、そのクラスおよび配下のクラスが、検査対象コードにおいて `Object` やそこへ続くアプリ内クラス以外を継承せず、参照先へつながるモジュールも混ぜ込んでおらず、起動したアプリからも同じ結果が得られるときです。
そのようなオブジェクトではライブラリのメソッドが呼ばれないためです。
振り分け前は `nil` を返すため、この型はコントローラがリクエスト処理の中で `request` を読むことを前提にしています。
`sigfactory assumed` は、アプリが受け取る各型について、その前提の文を表示します。

メールボックスでは、`inbound_email` が `() -> ::ActionMailbox::InboundEmail`、`mail` が `() -> ::Mail::Message` です。
`inbound_email` は、メールボックスが `new` で受け取って保持する `@inbound_email` を読む Ruby 標準のアクセサです。
`mail` はそれに `mail` を委譲する `delegate` の行で、ソースを `Mail.new` で一度だけ解析します。
そのため、検査対象ファイルが `@inbound_email` に書き込んでいる場合は、どちらも `untyped` になります。
別のクラスで同じ名前の変数に書き込む `show` を呼んでも、メールボックスの型は維持されます。
`sigfactory assumed` は、Action Mailbox が振り分ける inbound email でメールボックスが生成されること、およびアプリが inbound email の `@mail` に書き込まないことを前提として表示します。

メーラーでは、`message` が `() -> ::Mail::Message`、`mail` が `(?untyped headers) ?{ (untyped) -> untyped } -> ::Mail::Message` です。
`message` は `@_message` を読む Ruby 標準のアクセサで、メーラーは `initialize` で作った `Mail.new` をそこに保持します。
`mail` はそのメッセージに内容を詰めて返します。
検査対象ファイルが `@_message` に書き込むか、`process` または `message=` という名前のメソッドを呼ぶ場合は、どちらも `untyped` になります。
Action Mailer の `process` は、`mail` を呼ばなかったアクションのあとに `NullMail` を代入するためです。
`sigfactory assumed` は、アプリが `mail` と `message` をメーラーのアクション内で参照することを前提として表示します。
`deliver_now` と `deliver_later` は `untyped` のままです。
`rescue_from` のハンドラ、中断されたコールバック、設定された配信ジョブによって戻り値が決まるためです。

`Rails.application` は `() -> ::Shop::Application` です。
これは起動したアプリから得られる、アプリ自身の `Rails::Application` サブクラスです。
Railties はそのインスタンスを `@application` に保持します。
そのため、検査対象ファイルが `Rails.application =` を呼ぶ場合や、`Rails` になり得るオブジェクトの `@application` に書き込む場合は `untyped` になります。
そのクラスと `Rails::Application` には、起動したアプリが持つメソッドを並べた `untyped` のスケルトンを出力します。
`sigfactory assumed` は、起動時に設定されたアプリケーションがそのクラスのインスタンスのままであることを前提として表示します。

`respond_to do |format|` の `format` は `ActionController::MimeResponds::Collector` です。
起動したアプリに登録されているフォーマットごとにメソッドが定義されるため、`format.jsno` のような打ち間違いをエラーとして検出できます。
このオブジェクトは、Action Controller が呼び出しのたびに `Collector.new` で生成します。
アプリのファイルが `Collector` という名前をシンボルや文字列で参照する場合、この定数に代入する場合、またはこのクラスに別の `new` を定義する場合は、`format` は `untyped` のままにします。
起動後に実行されるコードがコントローラに別の `respond_to` を定義する場合も同様です。
`respond_to` 自体の戻り値は `untyped` のままです。

アプリのタイムゾーンの時刻オブジェクトが返す値にも型が付きます。
`Time.current` でも、時刻カラムでも同様です。
`year`、`hour`、`to_i` などは `() -> ::Integer`、`to_date` は `() -> ::Date` です。
`strftime`、`iso8601`、`to_fs` などの書式化メソッドは `::String` を返し、`past?`、`today?`、`before?` などの述語メソッドは `bool` を返します。
これらの本体は Ruby 標準の `Time` や `Date` のメソッドを呼び出すため、実際にどの定義が呼ばれるかも起動したアプリで確認します。
型の根拠となるメソッドをアプリや gem が別の本体で上書きしている場合や、`ActiveSupport::TimeWithZone` を継承するクラスが存在する場合は `untyped` のままにします。
`placed_at - other` は、時刻を引くと `Float`、期間を引くと時刻になるため `untyped` のままです。
この型は `Time.current` と同様に、次の前提に依存しています。

#### ライブラリが持つ値についての前提

上に挙げた `Rails.application`、`request`、`response`、`flash`、`session`、`errors` の型と、`Time.zone`、`Time.current`、メーラーの `message`、Devise の `current_user` の型は、ライブラリが変数に保持している値の型に基づきます。
`format` の型は、ライブラリが定数 `Collector` に保持しているクラスに依存しています。
Ruby では、どのコードからでもこうした値を別の値に差し替えられます。
検査対象コードが静的に見える形で差し替えている場合は、型を `untyped` のままにします。
ただし、書き込み先の名前を隠したコードを書くこともできます。

```ruby
Rails.public_send(writer, other)               # メソッド名が変数に入っている
controller.instance_variable_set(name, other)  # インスタンス変数名が変数に入っている
modules.first.define_method(reader) { other }  # 定数を書かずにクラスへ到達している
```

ソースコードを読むだけでは、こうした書き方をすべて見つけることはできません。
コードに手がかりが残っている場合は、型を `untyped` のままにします。
たとえば `Time.now.class.zone_default = zone` には書き込むメソッド名が明示されており、`Rails.public_send("#{name}=", other)` は `application=` になる可能性があります。
それ以外の書き方について、これらの型は **library values** という 1 つの前提を共有します。
アプリや gem のコードが、ライブラリが保持する値を書き込み先の名前を隠した形で差し替えない、という前提です。
対象はライブラリが保持する値だけです。
アプリ自身のクラス、定数、変数については、sigfactory はこのような前提を置きません。

- **どの型が依存しているか。** `sigfactory assumed | grep "library values"` で、アプリに適用される該当の型を 1 件ずつ表示します。
- **どれだけの呼び出しが依存しているか。** `sigfactory assumed` が出力する文を `config/sigfactory.rb` に書き写すと、これらの型はすべて `untyped` になります。
  その前後の `sigfactory stats` の差が、この前提に依存する呼び出しの数です。
- **前提が成り立たないアプリ。** その行を `Sigfactory.does_not_hold "library values: ..."` として残してください。

### メソッドの本体から結果の型を書く

この機能は既定ではオフです。
`config/sigfactory.rb` に次の 1 行を書くとオンになります。

```ruby
Sigfactory.infer_types = true
```

オンにすると、`sigfactory rbs` と `sigfactory check` はスケルトンを生成したあと、アプリ自身のメソッド本体とインスタンス変数への代入に型検査器が付けた型を取得します。
取得した型を書き出して再度型検査し、型が変化しなくなるまで繰り返します。
こうして得られるのは、アプリが読み込む型定義のもとで型検査器が受け入れた型です。
12 回を過ぎても変化が続くときは、型のなかった箇所に型が付くだけの間は続けます。
それ以外の変化が残るときは打ち切り、最後の 2 回で一致した型だけを採用して、その旨を 1 行で報告します。

```rbs
# sig/sigfactory/shelf_tag.rbs
class ::ShelfTag
  @size: ::Integer
  def first: () ?{ (?) -> untyped } -> ::String
  def second: () ?{ (?) -> untyped } -> ::String
  def size: () ?{ (?) -> untyped } -> ::Integer
  def third: () ?{ (?) -> untyped } -> ::String
end
```

- メソッドに型が付くのは、本体の末尾と各 `return` に型があり、そのいずれも全体が `untyped` や `self`・`instance`・`class`・`top`・`void`・`bot` でないときだけです。型はそれらのユニオンになります。Ruby 標準の `raise` や `fail` で終わる経路は値を返さないため、型には加えません。たとえば本体の末尾が `raise ArgumentError if closed?` なら戻り値型は `nil` になります。これは、スーパークラスとミックスインがすべて判明しているクラスの本体に書かれたメソッドと、クラス・モジュール自身の特異メソッドに適用されます。モジュールのそれ以外のメソッドは `untyped` のままです（`Thread` がそのモジュールを取り込む可能性があり、`Thread#raise` は呼び出し元へ戻るためです）。アプリ内のいずれかのファイルが、クラスを問わず `raise` や `fail` を定義しているか、シンボル・文字列・キーとして参照している場合も、そのような出口を持つメソッドは `untyped` のままにします。
- アプリが読み込む既存の型定義で宣言されているメソッドは、その宣言を維持します。`initialize`、ライター（`name=`）、オーバーロードを持つメソッド、アプリのファイルで 2 回定義されているメソッド、ブロック内で定義されているメソッド、既存の型定義が宣言するメソッドを上書きするメソッドも同様です。
- アプリ自身のクラスやモジュール間で互いに上書きし合う同名メソッドは、すべてに同じ 1 つの型が付くか、すべて `untyped` のままになります。型検査器はオーバーライド側の型と親側の型の整合性を検証しないためです。
- インスタンス変数には、そのクラス内で代入される値の型のユニオンが付きます。`initialize` で代入するか、参照するメソッドのすべての経路で先に代入する場合を除き、`nil` も加わります。モジュールから書き込まれる変数、インスタンスメソッド外で書き込まれる変数、同じ継承階層内の別クラスからも書き込まれる変数は `untyped` のままです。Rails アプリではないプロジェクトでは、呼び出し側のコードがテキストに現れません。sigfactory は、呼び出し側が `instance_variable_get` や `instance_variable_set` でオブジェクトの中に手を入れないことを前提とします。プロジェクト自身のコードがそうしている場合は `untyped` のままです。
- 分岐の片方が `untyped` になる値は、どこに現れても `untyped` として扱います。`x` が `untyped` のとき、`[1].map { c ? "s" : x }.first` には型が付きません。ハッシュリテラルの `untyped` なキーや値も同様です。型検査器単体ではそのような分岐を除いて `String` と推論してしまうためです。
- 値の中の呼び出しが、`untyped` な引数によって複数のオーバーロードから 1 つを選んでいる場合、その値は `untyped` になります。型検査器は最初に一致するオーバーロードを選んでしまうため、`value` が `untyped` だと `Array(value)` が `Array(nil)` の空タプルになってしまいます。
- 値が最終的に取り得る候補の 1 つが `untyped` なら、その値は `untyped` になります。型検査器は `if x then y end` の `y` が `untyped` のとき、`nil` とまとめて `nil` に潰してしまうためです。
- `nil?` の結果のような述語型は `bool` として出力します。
- 戻り値型を呼び出し側から逆算することはありません。

同じ反復処理の中で、アプリ自身の private メソッドと各 `initialize` の引数にも、すべての呼び出し元から渡される値の型を付けます。

```rbs
class ::Tally
  def initialize: (::Integer base, ?::Integer step) ?{ (?) -> untyped } -> void
  private def scaled: (::Integer | nil value, ::Integer by) ?{ (?) -> untyped } -> ::Integer
end
```

- Ruby では private メソッドを呼べるのはそのクラスのインスタンスだけなので、呼び出しはすべて型検査器が把握している呼び出しに限られます。`Tally.new(3, 2)` は引数を `initialize` に渡します。独自の `initialize` を持たないサブクラスの `new` も同様です。
- 引数の型は、すべての呼び出し元が渡す値の型のユニオンです。`nil` が加わるのは、`nil` または `nil` になり得る値を渡す呼び出しがあるときだけです。引数に型が付くと本体の型推論にも使われるため、次の反復でさらに多くの型が決まることがあります。
- `untyped` な値を渡す呼び出しが 1 つでもあれば、その引数は `untyped` のままにします。引数を省略してデフォルト値に任せる呼び出しは、そのデフォルト値を渡したものとして扱います。`def pack(size = 1)` なら `1` です。`Current.user` のようにリテラルでないデフォルト値は、アプリ内で型検査器がその型を決められれば、その型を渡したものとして扱います。デフォルト値が配列やハッシュのときは `untyped` のままにします。スプラット・キーワードスプラット・`...` で渡す呼び出しがあるとき、型検査器が確認した呼び出しが 1 件もないとき、または型検査器が把握できない経路から呼ばれ得るときは、そのメソッドの引数はすべて `untyped` のままにします。把握できない経路とは、検査対象コード内のどこかにある同名シンボルや文字列（`before_save :pack`）、そのクラス内で名前がリテラルでない `send` や `method`、そのインスタンスになり得る値への `send`、型検査器が解決できなかった同名呼び出し、継承階層の上下にある同名メソッドを指します。ヘルパーモジュールのメソッドは、テンプレート検査が無効なあいだは `untyped` のままです。
- 型検査器が `new` 呼び出しをすべて追跡できないクラスの `initialize` は `untyped` のままにします。どこかにある `untyped` な値への `new`、そのクラスの `Class.new`、`allocate`、モジュールや `Data`・`Struct` クラスの `initialize`、ライブラリクラス（モデル、コントローラ、ジョブ、例外など）を継承するクラス、独自に `new` を定義するクラス、`super` 経由で到達し得るサブクラスの `initialize` が該当します。
- 可変長引数（`*names`、`**options`）は、本体がリストを順に読むか、サイズを調べるか、スプラットで渡すだけであれば、すべての呼び出し元が渡す値のクラスを要素の型にします。
  本体が変更する、キーで読む、または丸ごと渡す可変長引数は `untyped` のままにします。スプラットやリスト、ハッシュで渡す呼び出しがあるときや、値のクラスが複数あるときも `untyped` のままにします。本体が値を位置で読むことがあり、全体に 1 つの型を付けるとその本体がエラーになるためです。
- モデルの `delegate` の行が定義するメソッドは、委譲先が起動したアプリから分かるとき、委譲先のメソッドと同じ引数を受け取ります。`delegate :email, to: :customer` なら `def email: () -> ::String` です。`allow_nil: true` のときは、委譲先が `nil` なら何を渡しても `nil` が返るため、どんな引数も受け取ります。
- ブロック引数は `untyped` のままにします。[必要なメソッドの interface](#本体が必要とするメソッドの-interface-を引数につける) は付けられます。
- アプリの public メソッドの引数には、検査対象のコード、テンプレート、テスト、スクリプトにあるすべての呼び出し元が渡す値の型が付きます。ほかの何かがそのメソッドを実行し得るときは `untyped` のままにします。Rails が名前で呼ぶとき、ライブラリが一致する引数でその名前を呼ぶか、その名前をシンボルや文字列で持つとき、検査対象外のファイルにその名前があるときです。前提が 1 つあります。ライブラリは名前を部品から組み立てて呼ばない、というものです。`sigfactory assumed` が、この前提をこうした引数の件数とともに表示します。`Sigfactory.does_not_hold` で取り下げられます。gem には誰も読んでいない呼び出し元があるため、gem の public メソッドの引数は `untyped` のままにします。
- テストが、こうしたメソッドに `nil` かもしれないインスタンス変数を渡すことがあります。
  `@customer = Customer.first` のあとに `ReminderJob.new.perform(@customer)` と書いた場合がそうです。
  どのコードもその `nil` を見ないと分かれば、引数の型は `::Customer` だけになります。
  引数を読む箇所がすべて、`nil` にないメソッドをその値に対して呼んでいるか、そうした呼び出しのあとにある場合です。値を渡した先の、同じオブジェクトのメソッドも同じように確かめます。
  このとき `nil` は必ず `NoMethodError` で止まります。
  本体が先に値を条件に使う、変数に保存する、別のオブジェクトに渡すときは `untyped` のままにします。
  `app/` のコードがその変数を渡す場合も `untyped` のままです。`return unless ready?` のような条件が `nil` を除いているかもしれないためです。
- アプリの外に出ないオブジェクトのクラスでは、ライブラリが別のオブジェクトに対して同じ名前を呼んでいても、引数に型が付きます。
  sigfactory は、`new` で作られたオブジェクトを、コードが書く変数、メソッドの結果、ブロック、リストに沿ってたどります。
  オブジェクトがライブラリに渡るときと、計算した名前でクラスを探し得るコードがあるときは、その名前のすべての呼び出しを再び数えます。
- リクエストの値を渡される引数には、その値が取り得るクラスを付けます。
  コントローラに `Redemption.new(params[:code])` があれば、`code` は `(::ActionController::Parameters | ::ActionDispatch::Http::UploadedFile | ::Array[untyped] | ::Float | ::Integer | ::String | bool)?` です。
  JSON の本文、ファイルの付いたフォーム、`?code[]=1` のようなクエリが、それぞれの値を入れ得るためです。
  `params[:code]` という読み取り自体は `untyped` のままなので、コントローラの `params[:code].strip` はエラーになりません。
  アプリのコードや、コントローラに加わる gem のメソッドがそのキーに書き込むとき（どのキーに書くか分からないときも）、独自のパーサでリクエストを読むとき、`format: :json` のようにルートがほかのクラスの既定値をそのキーに与えるとき、型検査器がこれらのクラスのどれかについてメソッドの本体をエラーにするときは、`untyped` のままにします。
  `params[:gift]` を持つコードはどれもそこに書き込めるため、`params[:gift][:code]` には型を付けません。
- コードがその場で変換するリクエストの値には、変換した結果に型を付け、値そのものは `untyped` のままにします。
  `@page = params[:page].to_i` なら `@page` は `::Integer`、`.to_s` なら `::String`、`.to_f` なら `::Float` で、`&.` で呼べばそこに `nil` が加わります。
  値がどのクラスであっても、変換は Ruby 標準のものか、メソッドがなく例外になるかのどちらかだからです。
  そのキーについて上の引数が `untyped` のままになる場合と、アプリや gem がそれらのクラスの変換を書き換えているか、`method_missing` を加えている場合には、型を付けません。

`untyped` のまま残ったメソッドと変数は、`sigfactory untyped` に理由とともに表示されます。
推論結果は `.sigfactory/results.json` に、依存する入力（facts、アプリ自身の型定義ファイル、`Steepfile`、コレクションのロック、検査対象の各ファイル、sigfactory 自身のコード）から作ったキーとともに保存されます。
いずれも変わっていなければ型検査器には再問い合わせしません。
このファイルは [facts と同じく](../commands/README.ja.md#facts-と-git) git に入れないキャッシュです。
ファイルがなければ `sigfactory check --frozen` が反復推論をやり直し、その結果とコミット済みシグネチャを比較します。
1 回の反復は検査対象ファイル全体の型検査 1 回に相当し、scarp を使うアプリでもこの処理には Steep を使います。
scarp は `@x ||= value` の代入型や、`untyped` な引数がどのオーバーロードを選んだかをまだ返さないためです。
オープンソースの Rails アプリ 2 つでの計測では、34 秒（3 回）と 171 秒（5 回）かかりました。

#### ライブラリが呼ぶ名前についての前提

ほかのコードによって再定義される可能性のあるメソッドは `untyped` のままにします。
動的に計算した名前でメソッドを呼ぶ行は、メソッド定義用のメソッドを呼び出す可能性があります。
そのような行が 1 つあるだけで、アプリのメソッドの大半が `untyped` になってしまいます。
そこで sigfactory は、その行が呼び出し得る名前を解析します。

```ruby
class Page
  def self.load(rows, side) = rows.public_send(side)
  def self.top(rows) = load(rows, :first)
end
```

アプリ内で `load` を呼ぶコードは、いずれも `:first` を渡しています。
したがって、この `public_send` は `first` だけを呼ぶものとして扱います。
一方で、ライブラリも受け取ったオブジェクトのクラス経由で `load` を呼ぶことがあります。
sigfactory は bundle 内の Ruby ファイルを走査し、そうした呼び出しを探します。
対象は `load` を直接呼んでいる箇所と、名前を定数・グローバル変数・クラス変数から取得している呼び出しです。
これに対して、`load` という名前を引数やオブジェクト経由で受け取る呼び出しや、実行時に文字列として組み立てる呼び出しは、どのファイルを読んでも特定できません。
これらについて、メソッド本体からの型推論は **library names** という 1 つの前提を共有します。
そうした呼び出しが `side` に渡す名前は、アプリ自身のコードが渡す名前のいずれかに限られる、という前提です。

- **どこで使われているか。** `sigfactory assumed | grep "library names"` で、アプリ内の該当行を 1 件ずつ表示します。メソッド本体から推論した型のうち、最大で何件がこの前提に依存しているかも併せて表示します。
- **どれだけの呼び出しが依存しているか。** その文を `config/sigfactory.rb` に `Sigfactory.does_not_hold "library names: ..."` と書き写すと、その行は任意の名前を呼び得るものとして扱われます。その前後の `sigfactory stats` の差が、この前提に依存する呼び出しの数です。
- **前提が成り立たないアプリ。** その行をそのまま残してください。

#### プロジェクトの外のコードについての前提

プロジェクトのファイルには、一緒に動くコードのすべてが書かれているわけではありません。
gem の利用者は、gem のクラスを開き直したり、継承してメソッドを上書きしたりできます。
gem のどの行を読んでも、それはわかりません。

```ruby
class Step
  def title = "plain"
  def label = title      # 利用者のクラスが title を上書きしない限り String
end

def self.settings(path) = load(path)      # 利用者が指定するファイル
```

メソッドの本体から推論した型は、いずれも「そうしたコードは型を変えない」ことを前提にしています。
この前提の名前は **outside code** です。
パスが実行時に決まる `load` があっても、型が変わる可能性が高くなるわけではありません。
そのため `load` も、`require` と同じくこの前提に基づいて扱います。
そうしたファイルをテンプレートとして最上位で実行する行（`ERB.new(File.read(path)).result` や `result_with_hash`）も同じです。
ただし、コードを実行するテンプレートのタグ（`<%`。`<%#` と `<%%` は除きます）がプロジェクト内のファイルか文字列にある場合は、それが実行されるファイルかもしれないので、従来どおりに数えます。
呼び出し元の束縛で実行する `result(binding)` は、呼び出し元のローカル変数や変数を書き換えられるので、含めません。
利用者がプロジェクトのメソッドに渡すブロックとモジュールも同じです。

- **対象にならないもの。** プロジェクト自身のコードには、この前提を置きません。`load` が実行し得るプロジェクト内のファイルは、ほかのファイルと同じように読みます。モジュールを指定した `load` は、今までどおりメソッドを再定義し得るものとして扱います。プロジェクト内の文字列にクラスのコードが書かれている場合（`File.write(path, "class Step; def title = 1; end")`）は、そのファイルを `load` する可能性があるため、文字列に出てくる名前のメソッドを再定義し得るものとして扱います。変数への代入など、メソッドの定義以外のこともする文字列なら、どのメソッドも再定義し得るとみなします。ブロックを別のオブジェクトの上で実行するメソッド（`instance_exec(&block)`）や、渡されたモジュールをオブジェクトに加えるメソッドがある場合、プロジェクト自身が書いたブロックとモジュールは、どれもそこに渡され得るものとして読みます。プロジェクトがライブラリのモジュールを渡している場合は、その中身がわからないため、どのメソッドも再定義し得るとみなします。
- **プロジェクトが文字列から作るコード。** クラスのコードがそのまま書かれた文字列は読みます。プログラムが加工したり組み立てたりしてから実行するコード（`code.split("one").join("two")`）は読めないため、型を変えないものとして扱います。そのようなファイルが `B` の `title` を別の型に変えていても、`B#title` の型は元のままになります。
- **どこで使われているか。** `sigfactory assumed | grep "outside code"` で、この前提に依存する型の数とともに表示します。パスが実行時に決まる `load`、`require`、`require_relative` の行と、そのようなファイルをテンプレートとして実行する行も、1か所ずつ表示します。プロジェクトがコードを作っている場合は、その行を確認してください。メソッドオブジェクト経由の `require`（`each(&method(:require))`）、別名で呼ぶ `require`、名前を1つのシンボルか文字列で書いていない `send`（`send(*all)`）、`super` による呼び出し、文字列のコードの中にある `require`、パスが実行時に決まる `autoload` は、この一覧に出ません。
- **前提が成り立たない場合。** その文を `config/sigfactory.rb` に `Sigfactory.does_not_hold "outside code: ..."` と書き写してください。メソッドの本体から推論した型はすべてこの前提に依存するため、1 つも書かなくなります。

### 本体が必要とするメソッドの interface を引数につける

本体からの型推論がオンのとき、`untyped` のまま残った引数に、本体が必要とするメソッドを並べた RBS の interface を付けます。

```ruby
class Greeting
  def heading(person) = "Dear #{person.name},"

  def opening(person)
    return "Hello," if person.nil?

    "Hello #{person.name},"
  end
end
```

```rbs
# sig/sigfactory/greeting.rbs
class ::Greeting
  def heading: (::Sigfactory::_Needs_name person) ?{ (?) -> untyped } -> ::String
  def opening: ((::Sigfactory::_Needs_name & ::Object)? person) ?{ (?) -> untyped } -> ::String
end

# sig/sigfactory/_needs.rbs
module Sigfactory
  interface _Needs_name
    def name: (?) -> untyped
  end
end
```

interface は呼び出し側への要求を表します。
`name` を持たない値を渡すと、`heading` は例外を起こします。
`Greeting.new.heading(Order.new)` は、`sigfactory check` で ``Cannot pass `Order` as `person`: `Greeting#heading` needs a value that answers `name` `` というエラーになります。
Steep 単体で検査すると、値が `::Sigfactory::_Needs_name` に適合しないというエラーになります。
interface は具体的なクラスを決めず、`person` の正体も述べないため、そこからほかの値に型が伝播することはありません。
interface のメソッドは、任意の引数を受け取って `untyped` を返します。

- 対象とするのは、例外なしに終了するすべての実行経路で引数に対して呼ばれるメソッドだけです。片側の分岐、`||=` の右辺、`rescue` に守られた箇所での呼び出しは含めません。ただし `rescue ActiveRecord::RecordNotFound` のように、メソッドがないときの例外を受け取らないクラスだけを書いた `rescue` なら、本体の最初にある、値そのものに対する呼び出しは含めます。引数の変数に別の値が再代入され得る箇所よりあとの呼び出しも含めません。ブロック内の呼び出しを含めるのは、`tap`、`then`、`yield_self`、`Mutex#synchronize`、Active Record の `transaction` のように、ブロックを 1 回だけ実行してから戻るメソッドに限ります。
- `nil` と `false` は個別に追跡します。`opening` のように本体が `nil` を受け入れるなら、型も `nil` を許容します。
- アプリ内の別メソッドへそのまま渡すだけの引数には、渡し先のメソッドが必要とする要件を引き継ぎます。
- `to_s` のようにあらゆるオブジェクトが持つメソッドは除外します。残るメソッドが 0 個になった引数は `untyped` のままにします。必要なメソッドのほかに本体がそうした共通メソッドも呼ぶ場合は、`(::Sigfactory::_Needs_name & ::Object)` のように交差型にします。
- `def greeting(name) = "Dear #{name},"` のように、本体のどこでも特定のメソッドを要求しない引数は、どんな値でも受け入れます。型の書き方は 2 通りです。`"Dear #{name},"` が `to_s` を呼ぶように共通メソッドだけを呼ぶ場合は、そのメソッドの interface にします（`def greeting: (::Sigfactory::_Needs_to_s name) -> ::String`）。`BasicObject` には `to_s` がなく、それ以外の値はすべて適合します。`def opening(formal) = formal ? "Good evening" : "Hi"` のように値に対して何も呼ばない場合は `top` にします。これらはいずれも具体的なクラスが判明した型ではないため、クラスや interface の件数とは合算しません。`.sigfactory/results.json` の該当行には `"any": true` が付き、出力した型が `takes` に入り、`sigfactory rbs` はその件数も出力します。追跡しきれなかった引数は `untyped` のままです。型を付けると検査器の指摘が増える引数も `untyped` のままにし、行には `"any": true` だけを付けます。すべての経路で必ず通る箇所だけでなく、すべての参照箇所を調べます。条件式に使う、そのまま返す、共通メソッドを呼ぶ、文字列・数値・レコードとの比較の右辺に置く、どんな値でも受け入れるアプリ内メソッドへ渡す、のいずれかだけであれば何も要求していないと判断します。`token.is_a?(String) && token.start_with?("wb")` のように先にクラスを確認する本体も、どんな値でも受け入れると判断します（確認後の処理が動くのは `String` のときだけだからです）。一方で `raise ArgumentError unless name.is_a?(String)` のように本体が明示的に値を拒否している場合は、そこに型を書けるため、どんな値でも受け入れるとは判断しません。`raise ReadOnlyError if closed?` のように、値と関係のない理由で終わる `raise` は影響しません。`RATES = { "a" => 1 }.freeze` に対する `RATES[name]` のように、コードに書かれたハッシュのキーとして探すだけの値に求めるのは `hash` だけなので、型は `::Sigfactory::_Needs_hash` になります。`@users[id] ||= find(id)` のキーも同じです。ただし、そのクラスが `@users` をハッシュとして作り、`@users.each_key` のようにキーを取り出す行がどこにもない場合に限ります。値をほかの場所に保存する場合や、ライブラリやブロックへ渡す場合も判断しません。この件数が示すのは、一部のオブジェクトにしかないメソッドを本体が要求していないことだけであり、どんな値でも例外が起きないことを保証するものではありません。たとえば `Integer(name.to_s)` は `name` に固有のメソッドを要求しませんが、`"x"` を渡すと例外になります。
- 特定の分岐だけで、または別の引数の値によって追加のメソッドを必要とする本体には、[オーバーロード](#ある道でだけ多くを求める本体) を付けます。
- 対象は、実行されるメソッド本体が静的に確定できるメソッドです。同名の別メソッドが動的に定義され得る場合は `untyped` のままにします。継承階層の上下のメソッドが代わりに呼ばれ得る場合は、すべての候補が共通して必要とするメソッドだけを付けます。

最終的な採否は呼び出し側で判断します。
sigfactory は interface なしとありの両方でコードを検査し、新たに増えた診断の 1 件ずつについて、実行されれば必ず例外になる呼び出しかを確認します。
次のすべてを満たす呼び出しだけを、確実に例外になると判断します。

- 渡された値が `nil`、`true`、`false` のいずれかであるか、アプリ自身のクラスのオブジェクトである。そのクラスにはサブクラスがなく、`ActiveRecord::Base` 以外のライブラリクラスを継承していない（`nil` かもしれないしオブジェクトかもしれない値は確実ではない）。
- 渡された値が、呼び出し箇所でリテラル、`self`、インスタンス変数、`Order.new`、アプリ自身のメソッド呼び出し、またはそれらだけを保持するローカル変数として書かれている（配列やハッシュの要素は、検査器が書き込み時の型を保持し続けるため確実ではない）。
- 本体が必要とするメソッドを、シグネチャに現れない方法（`def row.name`、実行時の `extend`、`method_missing` など）で値に追加し得るコードが存在しない。
- 本体はそのメソッドをほかの処理より先に呼ぶため、その前に実行が終了することがない。
- 本体が必要とするメソッドの中に、`transaction` のようにブロックなしのオーバーロードを 1 つも持たないものが含まれていない（検査器はそうしたメソッドを interface のメソッドとして認めず、そのメソッドを持つ値までエラーにしてしまうため。`nil`、`true`、`false` には関係しない）。
- 呼び出しが、テスト、`rescue` に守られた箇所、何かを呼ぶ `ensure` を伴う箇所、Ruby 標準のコレクションと relation の反復以外のブロック内にはない。遅延実行されるメーラーやジョブの呼び出しでもない。

`heading(Customer.find_by(id: 1))` のように、`nil` を受け入れない本体へ `nil` になり得る値を渡す呼び出しは、ほかの呼び出しの可否とは切り分けて扱います。
この場合は引数を `nil` も許容する `::Sigfactory::_Needs_name?` にします。その呼び出しは顧客が見つからなければ例外になりますが、検査では報告しません。一方で `heading(order)` はこれまでどおりエラーになります。

ほかの条件が 1 つでも欠けていれば、その interface を取り下げて引数を `untyped` に戻します。
このため、interface によって `sigfactory check` で増えるのは、確実に例外になる呼び出しの報告だけです。
さらに、通常の `steep check` と同じくシグネチャのみによる検査も行い、その検査でだけエラーが出る場合も interface を取り下げます。

`.sigfactory/results.json` の `interfaces` には、引数ごとに必要なメソッド、または付かなかった理由が記録されます。
具体的なクラスは不明なままなので、`sigfactory untyped` は `untyped` の箇所の後に、これらの引数を interface 名とクラスが決まらない理由とともに 1 行ずつ表示します。
`sigfactory stats` は、これらの引数への呼び出しを型付きの呼び出しには含めず、`interface only` として分けて集計します。

#### Active Record が受け取るクラス

```ruby
class Basket
  def place(customer) = Order.create!(customer: customer, note: customer.email)
end
```

```rbs
def place: (::Customer customer) ?{ (?) -> untyped } -> (::Order & ::Order::_Unsaved)
```

この場合は具体的なクラスまで特定できます。
`Order` は `belongs_to :customer` を宣言しており、そのライターは `Customer`、`nil`、`false` 以外の値を受け取ると何も書き込まずに `ActiveRecord::AssociationTypeMismatch` を発生させます。
さらに `nil` と `false` には `email` メソッドがないため、`Customer` 以外の値を渡した `place` の呼び出しが正常に戻ることはありません。
`Basket.new.place(Coupon.new)` は ``Cannot pass `Coupon` as `customer`: `Basket#place` needs a value of class `Customer` `` というエラーになります。

- 対象とするのは、`order.customer = value` と、`new`、`create`、`create!`、`assign_attributes`、`update`、`update!` に渡す `customer:` です。メソッド呼び出しの場合と同じく、本体のすべての実行経路で通ること、および呼び出し側の条件を満たすことが必要です。
- 対象は、関連先クラスが 1 つに定まる `belongs_to` だけです。ポリモーフィック関連は任意のレコードを受け入れ、`has_one` は別関連を経由することがあります。`where(customer: value)` のような検索はキーや配列も受け入れます。
- `customer=` の実装は起動したアプリに問い合わせます。モデル自身とそのすべてのサブモデルで、同じクラスの `belongs_to` に対して Active Record が生成したメソッドでなければなりません。サブモデルは `belongs_to :customer, class_name: "Coupon"` のように再宣言でき、`composed_of :customer` は独自のライターに置き換えるためです。テスト内のクラスのようにソース上にだけ現れるサブクラスがある場合も対象外です。
- ほかのクラスのふりをするプロキシオブジェクトを作るクラスを、アプリのコードが参照していないことも条件です。Ruby 標準の `is_a?` を持たないクラス一覧は起動したアプリから取得します（`ActiveSupport::Deprecation::DeprecatedObjectProxy` など）。
- 呼び出しからライターまでの間にある Rails のメソッドは、sigfactory が確認済みのバージョンでなければなりません。アプリ自身のコードがその間に入る場合も対象外です（モデル自身の `customer=` や `initialize`、それを持ち込み得るモジュール、アプリ内クラスが定義した `is_a?` など）。
- `def place(customer) = Order.create!(customer: customer)` のように本体が `nil` と `false` も受け入れる場合、型は `(::Customer | false)?` になります。RBS の `create!` は `false` を受け入れないため、このメソッドには [本体のためのオーバーロード](#ある道でだけ多くを求める本体) も付きます。すべての呼び出しがわかっていて `false` を渡すものが無ければ、型は `::Customer?` になり、オーバーロードは要りません。
- 本体がほかにも必要とするメソッドのうち、クラスのシグネチャに宣言されていないものは、`(::Customer & ::Sigfactory::_Needs_shoe_size)` のように交差型で併記します。
- 呼び出し側の条件によりクラスの付与を取り下げる場合は、本体が呼ぶメソッドの interface を改めて確認します。
- クラスが付いた引数なので、その引数への呼び出しは型付きの呼び出しとして集計されます。`sigfactory rbs` はこうした引数の件数も出力します。

#### 渡した先が受け取る型

```ruby
class Signup
  def generate!(name:, email: nil) = Customer.create!(name: name, email: email)
end
```

```rbs
def generate!: (name: ::String, ?email: ::String?) ?{ (?) -> untyped } -> (::Customer & ::Customer::_Unsaved)
```

`generate!` は `name` をそのまま渡すだけなので、`Customer.create!` が `name:` に受け取る型が、そのまま `generate!` の受け取る型になります。
アプリのこうした引数に渡し先の型を付けます。
これは `generate!` の呼び出しから型が決まらない場合です。
渡される値の型がすべてわかっていれば、引数の型はそれらのユニオンになり、呼び出しが `generate!(name: 7)` だけなら `create!` の行がエラーになります。
この型は interface とは保証の性質が異なります。
interface のメソッドを持たない値を渡すと実行時に例外になりますが、`create!(name: :aki)` は Active Record が `Symbol` を `String` に変換するため動作します。
それでも `sigfactory check` は `create!` のこの呼び出しをエラーとして報告します。`generate!` に付く型は、それと同じ要件を伝えるものです。
[Lean の証明](../../verification/interface_parameters/HandedOn.lean) では、値が渡し先の受け取る型に収まるとき、かつそのときに限り、メソッドの呼び出しが渡し先のシグネチャを満たすことと、それより広い型では満たせないことを示しています。

- 引数の参照はすべて、別の呼び出しの引数として渡される形でなければなりません（位置引数でもキーワード引数でも可）。変数への再代入も不可です。`name || "Guest"` もこの参照に含めます（`nil` と `false` 以外の値はそのまま渡り、`nil` と `false` も許容するようにします）。引数にメソッドを呼ぶ、条件式に使う、文字列・配列・ハッシュに入れる、そのまま返す本体にはこの型は付きません。型が表すのは呼び出し側が渡してよい値であり、本体が扱う値の型そのものではないからです。
- 本体のすべての実行経路で、その型の箇所へ渡されなければなりません。渡し先によって型が異なる場合は、すべての渡し先が受け入れる共通の型があればそれを付けます。
- 型は、渡し先について型検査器が示したものを採用します。モデルのメソッドでは、呼び出しの形に適合し得るオーバーロードが受け取る型のユニオンになります。`untyped` の箇所や、型変数・Proc・レコード型を含む箇所からは型を付けません。配列やハッシュの要素型は `untyped` でもかまいません（たとえば `Order.where(customer: x)` は要素型を問わないハッシュも受け入れます）。
- 配列、ハッシュ、文字列の中身は渡し先に届くまでに書き換わることがありますが、配列が配列であること自体は変わりません。そのため `::Array[::String]` と書くのは、`def named(names) = Customer.where(name: names)` のように渡す前にほかの処理が一切動かないときだけです。それ以外の本体では `::Array[untyped]` とし、`"paid"` のようなリテラル型は `::String` に広げます。
- デフォルト値は、その型のリテラルでなければなりません。`def generate!(name: nil)` は `nil` を受け入れない箇所へ `nil` を渡すため、`name` は `untyped` のままにします。
- どの部分もその型に当てはまらない値を渡す呼び出しは、その値を渡し先に直接書いたときと同様にエラーになります。`Signup.new.generate!(name: 7)` は ``Cannot pass `Integer` as `name`: `Signup#generate!` needs a value of type `String` ``、`Customer.create!(name: 7)` は `Customer.name takes String, not Integer.` です。Active Record が `String` に変換する `:aki` も同様です。
- 型検査器がエラーにする呼び出しがそれ以外であれば、型を取り下げてエラーを出しません。`nil` を渡し得る呼び出し、その型の値も含み得るユニオン型の値を渡す呼び出し、テスト内の呼び出し、発生した例外を周囲のコードが捕捉する呼び出しがこれに該当します。
- Rails アプリ以外のプロジェクトではこの型を付けません。ライブラリのシグネチャが実際には動く値までエラーにすることがあり、アプリであれば呼び出し側で検出できますが、gem では呼び出し側が手元にないためです。
- `sigfactory rbs` はこうした引数の件数を出力します。`.sigfactory/results.json` では、引数が必要とするものの中に、先頭に `=` を付けた型が記録されます。

#### インスタンス変数に入れた値

```ruby
class EmailSettings
  def initialize(env) = @env = env
  def from_address = @env["MAILER_FROM_ADDRESS"].presence
end

class ReceiptMailer < ApplicationMailer
  def receipt(customer)
    @customer = customer
    mail(to: @customer.email)
  end
end
```

```rbs
def initialize: (::Sigfactory::_Needs_index env) -> void
def receipt: (::Sigfactory::_Needs_email customer) -> untyped
```

インスタンス変数の読み取りを、引数の読み取りとして追跡します。
次の 3 つのケースがあります。

- **値を代入した同じ実行の中で使う場合**
  `receipt` がこれに当たります。
  `attr_reader` 経由でも、自身の別メソッドを呼んだ先でも、`Import::Avatar.new(user).attach` のようにその場で生成したオブジェクトの中でも追跡します。
  意味はほかの interface と同じで、必要なメソッドを持たない値を渡すと呼び出しは正常に終わりません。
- **クラスのどのメソッドも、その変数に特定のメソッドを要求しない場合**
  引数はどんな値でも受け入れます。
  そのような引数と同じく、`top` または共通メソッドだけの interface を出力します。
- **オブジェクトの別メソッドだけが使う場合**
  `from_address` がこれに当たります。
  `EmailSettings.new(nil)` 自体は例外を起こさないため、保証できる内容は弱くなります。
  そのような値で生成したオブジェクトには、正常に終わらない public メソッドが存在する、という意味になります。
  interface には、各 public メソッドが必ず呼ぶメソッドを並べます。
  `sigfactory check` がこれを理由に呼び出しをエラー報告することはありません。
  ほかの値を渡す可能性のある呼び出しがあれば、interface のほうを取り下げます。
  `sigfactory rbs` が件数を表示し、`.sigfactory/results.json` では `kept` の印が付きます。

いずれの場合も、そのインスタンス変数への書き込みがこの 1 か所だけであることが条件です。
クラス自身、継承階層の上下のクラス、組み込んだモジュール、属性のライター、動的に組み立てた名前による書き込みをすべて調べます。
`initialize` 以外のメソッドが値を代入した場合は、ほかのコードが動く前の読み取りだけを追跡します。
ほかのコードが、同じオブジェクトで同じメソッドをもう一度実行する可能性があるためです。

#### ある道でだけ多くを求める本体

```ruby
def label(book)
  book.special? ? "#{book.title} by #{book.author}" : "#{book.title}"
end

def line(book, full: false)
  full ? "#{book.title} by #{book.author}" : "#{book.title}"
end
```

```rbs
def label: (::Sigfactory::_Needs_special_p_and_title book) ?{ (?) -> untyped } -> ::String
         | (untyped book) { (?) -> ::Sigfactory::for_the_body_alone } -> ::String
def line: (::Sigfactory::_Needs_title book, ?full: (false | nil)) ?{ (?) -> untyped } -> ::String
        | (::Sigfactory::_Needs_author_and_title book, ?full: untyped) ?{ (?) -> untyped } -> ::String
        | (untyped book, ?full: untyped) { (?) -> ::Sigfactory::for_the_body_alone } -> ::String
```

`label` は、どの分岐を通っても `special?` と `title` を呼びます。
そのため、呼び出し側が渡す値に要求されるのはこの 2 つです。
本体は `author` も呼びますが、interface には含めません。
どの分岐で呼ばれるかを型だけでは表現できないからです。
最後のオーバーロードは、この本体を検査するためだけのものです。
型検査器は本体を検査するとき、すべてのオーバーロードを統合して引数の型を決めるため、本体内の `book` は `untyped` になります。
一方、呼び出し側には引数に一致する最初のオーバーロードが適用されます。
`for_the_body_alone` は、決して返らないことを表す型 `bot` の別名です。
ブロックなしの呼び出しも、型が判明している値を返すブロックを渡す呼び出しも、このオーバーロードには一致しません。
戻り値が `untyped` のブロックを渡す呼び出しだけは一致するため、そのような呼び出しでは `book` について何も報告しません。
Steep も scarp も同様に動作します。

`line` が `author` を必要とするのは `full` が真のときだけであり、`full` の値はたいていの呼び出しで静的に分かります。
そこで、`author` を持たないページを渡す `line(page)` は通り、`line(page, full: true)` は `` `Shelf#line` takes no such call: `book` has to be a value that answers `title`, and `author` too when `full` is true `` というエラーになります。
次の両方を満たす引数を、このような切り替え用の引数として扱います。

- 本体がその引数だけを条件に分岐し（`if full`、`full && ...`、`return unless full`）、メソッド内でその引数に再代入されない。
- その引数自身には interface が付かず、別の省略可能な位置引数の後ろにある省略可能な位置引数でもない。

`true` か `false` か型検査器に分からない値を渡す呼び出しでは、両方の分岐で必要なメソッドを値が持っている必要があります。
それによって正しい可能性のある呼び出しまでエラーになる場合は、切り替えの扱いをやめ、どの分岐でも必要なメソッドだけを引数に付けます。

`book.author if full` のように、切り替え引数の値によっては本体が何も要求しないことがあります。
そのときに実行される読み取りをすべて追跡できた場合は、その値に対応するオーバーロードに `top` または共通メソッドの interface を書きます。
追跡できなかった場合は `untyped` とし、その引数は型のない引数として集計します。
ブロックを受け取るメソッドで、本体用のオーバーロードが付いた引数も、型のない引数として集計します。

### テストなどオートローダーが読み込まないコード

テストファイルや `autoload_lib(ignore: %w[ext])` で除外されたファイルなど、`Steepfile` の検査対象でありながらオートローダーが読み込まない Ruby ファイルについても、実行のたびに Prism でソースコードを解析してスケルトンを生成します。
facts には保存しないため、テストを編集してもアプリを再起動する必要はありません。
テストを型検査に含めるには、`Steepfile` の `check` に `test` を追加します。

```ruby
# Steepfile
target :app do
  signature "sig"
  check "app", "test"
end
```

`sigfactory init` は `check "app", "lib"` を生成し、`test` の追加はアプリの判断に任せています。

ソースコードからは、静的に確定できる情報のみを抽出します。

- スーパークラス、`include`・`extend` するモジュール（Ruby の定数探索と同様に内側から解決）、および定数
- `def`、`attr_reader`、`attr_writer`、`attr_accessor`、`alias`、`alias_method`、Active Support の `delegate`（周囲の可視性にかかわらず `private: true` がなければ public）で定義されたメソッドと、その可視性・引数
- `ActiveSupport.on_load`、`Rails.application.config.to_prepare`、`Rails.application.reloader.to_prepare`、`after_initialize` のブロック内で定義されたクラス・モジュール・定数（ブロックの外に書かれたものとして扱います。ブロック内のメソッドやマクロはフレームワークのクラス上で動くため読み取りません）
- リテラルのメンバーを持つ `Struct.new` と `Data.define`
- Action View のタグビルダーに対する `tag.lexxy_prompt` のような呼び出し（既存の型定義がなければ `untyped` メソッドとして出力します）

オートローダーも読み込むクラスは Ruby から取得した構造を維持し、ソースのみに定義されたメソッドや定数だけを追加します。
2 つのファイルで同じメソッドが異なる形で定義されている場合は、任意の引数を受け取る public メソッドとして扱います。
`define_method`、ブロックや条件分岐内の `def`、上記以外のブロック内のクラス、他のクラスやモジュール内に名前空間付きで書かれた `class Admin::Report`、`prepend` など、ソースだけでは確定できないものは出力しません。

Rails は `test`、`setup`、`teardown` のブロックをテストインスタンスを self として実行します。
Rails の RBS にはこれらのブロックの self 型がないため、そのままでは Steep がアサーションをクラスメソッド呼び出しとして誤認します。
アプリが `ActiveSupport::TestCase` を再オープンまたは継承している場合、sigfactory は `sig/sigfactory/active_support/test_case.rbs` に self 型付きで宣言します。

```rbs
class ::ActiveSupport::TestCase
  def self.test: (untyped name) ?{ () [self: instance] -> untyped } -> untyped
  def self.setup: (*untyped) ?{ () [self: instance] -> untyped } -> untyped
  def self.teardown: (*untyped) ?{ () [self: instance] -> untyped } -> untyped
  def regular: (?untyped name) ?{ (?) -> untyped } -> untyped
end
```

アプリ自身の RBS で宣言されているブロックメソッドはそちらを優先します。
サンプルアプリの `test/` は診断ゼロで通過し、テスト内のカラム名の打ち間違いも `app/` と同様に報告されます。

```
test/models/order_test.rb:16:29: [error] Order has no column staus. Did you mean status? (columns: id, customer_id, coupon_id, status, total, placed_at, note, created_at, updated_at)
```

RSpec はサンプルグループ（`describe`・`context` と、その `x`・`f` 付きの形。`RSpec.` の有無を問わない）のブロックを新しいクラス上で実行し、その中の example・フック・`let` のブロックをそのクラスのインスタンスを `self` にして実行します。
オートローダーが読み込まない検査対象ファイルでは、sigfactory はグループごとに 1 つのクラス `Sigfactory::Specs::<パス>L<行>` として扱います。
親クラスは外側のグループで、いちばん外側では `RSpec::Core::ExampleGroup` です。
グループ内の `def` と、`let`・`let!`・`subject` の名前はそのクラスの `untyped` なメソッドになるため、ヘルパー名の打ち間違いを書いた場所で検出できます。
sigfactory はグループの DSL をそのクラスの特異クラスに定義し、`it`・`before`・`let` などのブロックの `self` をグループのインスタンスにします。
さらにグループのブロック開始行に `# @implements` を補うため、Steep も scarp もそのブロックをクラス本体として検査します。
ブロックを波かっこで書いたグループ、`do` の後ろに同じ行で何かが続くグループ、`shared_examples` のブロック、ほかのブロック内にあるグループは、従来の `self` のままです。
検査対象ファイルのトップレベルにある `RSpec.configure` ブロックで、`config.include FactoryBot::Syntax::Methods` のように定数だけを渡したモジュールは、いちばん外側の各グループに `include` されるため、どのグループからもそのメソッドを呼べます。
`config.include Helpers, type: :feature` のようにメタデータで絞り込むモジュールは、一部のグループにしか適用されないため `include` しません。
rspec-core は、アプリが別のフレームワークを指定しない限り、`RSpec::Matchers` と `RSpec::Mocks::ExampleMethods` もすべてのグループに組み込みます。
development 環境での起動では通常これらは読み込まれません。
そこで sigfactory は、`test/test_helper.rb`・`spec/spec_helper.rb`・`spec/rails_helper.rb` が文字列リテラルで `require` しているファイルと、そこから `test/` や `spec/` 配下へ `require_relative` しているファイルを、実行せずに解析します。
Reflect はほかの facts をすべて読み取ったあと、そのうちアプリの bundle にある gem の `lib` ファイル（`rspec/rails` など）を `require` し、2 つのモジュールが読み込まれたら外部クラスと同様に `untyped` のスケルトンを生成します。
アプリのファイルと Rails のファイルは `require` しません（`rails/test_help` は `require` するとテスト用データベースのスキーマを整えてしまうためです）。
facts の `test_libraries` には、ファイルごとに記述元のヘルパー、gem、`require` しなかった理由、`require` 時に例外や終了が起きた場合はその例外クラスを記録します。
いちばん外側の各グループはこれらのモジュールを `include` しますが、検査対象ファイルが `config.expect_with` や `config.mock_with` に `:rspec` 以外を指定している場合は組み込みません。
検査対象コードが参照する定数のうち、そのファイルを `require` して初めて定義されるクラスやモジュールも同様に生成します。
たとえば `test/test_helper.rb` が `capybara/rails` を `require` して `ActionDispatch::IntegrationTest` に `include` する `Capybara::DSL` が該当します。
Minitest のテストでも RSpec でも同じです。
`be_placed` のように RSpec が `method_missing` で提供する述語マッチャーは、従来どおりエラーとして報告されます。

**テストで残りやすい診断**
読み込み済みの RBS に定義がないヘルパー（コレクションに型定義がないシステムテストの `visit` や `assert_text` など）の呼び出しは未定義メソッドのエラーになります。
`ActionDispatch::IntegrationTest` と `ActionDispatch::SystemTestCase` のサブクラスではルートヘルパーが利用できます。
スーパークラスの型定義がないテストクラスはスーパークラスなしで出力されるため、ブロック内の self がクラスのままになります。
これらは `sigfactory baseline` に記録しておくことで、新しく発生した問題だけを検出できます。

### アプリ自身の型定義が優先されます

アプリ自身の RBS ファイルとは、`sig/` 配下のうち `sig/sigfactory/` を除いた `.rbs` ファイル（`rbs-inline` が `sig/generated/` に出力するファイルを含む）を指します。
sigfactory は、これらで宣言されているメソッド、属性、エイリアス、定数、スーパークラスを出力から除外します（モデルについても同様です）。

```ruby
# app/services/payments/card_charge.rb
# rbs_inline: enabled

  #: () -> Money
  def amount = @order.total
```

`bundle exec rbs-inline --output=sig/generated app` のあとで `sigfactory rbs` を実行すると次のようになります。

```
$ bundle exec sigfactory rbs
removed sig/sigfactory/payments/card_charge.rbs
```

`rbs-inline` は有効化されたファイル内のすべてのメソッドを宣言するため、sigfactory のスケルトンに出力すべき内容がなくなり、ファイルが削除されます。
手書きの `.rbs` ファイルで 1 つのメソッドだけを宣言することもでき（例: `test/fixture/shop/sig/shipping_quote.rbs` の `ShippingQuote#price`）、その場合は宣言済みのメソッドだけを除いて残りのスケルトンを出力します。

sigfactory はクラス・モジュールごとに名前に対応するパスへ 1 ファイルずつ出力します（例: `Payments::CardCharge` は `sig/sigfactory/payments/card_charge.rbs`、モデルのスケルトンはモデルファイル内）。
そのため、1 クラスの変更は 1 ファイルの差分に収まり、削除されたクラスのファイルも自動で削除されます。

### ブロックの self 型、コントローラマクロ、`belongs_to` のデフォルト値

- **ブロック内で定義されたメソッド**
  Steep はブロック内の `def` を外側のクラスのメソッドとみなしますが、Ruby ではブロックのレシーバとなるクラスやモジュールに定義されます。
  sigfactory は検査器に渡すテキストのブロック開始行の末尾に `# @implements` や `# @type self` コメントを補います（アプリのファイル自体は書き換えず、行番号・列番号もずれません）。
  - `X = Data.define(...) do`、`Struct.new`、`Class.new`、`Module.new`: `# @implements ::X`
  - Concern の `class_methods do`: `# @implements ::Concern::ClassMethods` と、各 `def` 行に `# @type self: singleton(::Model)`（`module ClassMethods` 内の各 `def` にも同じ `@type self`）
  - `ActiveSupport.on_load(:active_storage_blob) do`: メソッド定義がある場合は `# @implements ::ActiveStorage::Blob`、ない場合は `# @type self: singleton(::ActiveStorage::Blob)`
  - `has_many :items do`: `# @implements ::Model::ItemsAssociationExtension` と、すべての関連が同じモデルを指す場合は各 `def` 行に `# @type self: ::Item::ActiveRecord_Associations_CollectionProxy & ::Model::ItemsAssociationExtension`
  - `scope :latest, -> { ... } do`: 各 `def` 行に `# @type self: ::Model::ActiveRecord_Relation`
  - インスタンス上で実行されるコールバック（`before_action do`、`before_save do`、`rescue_from KeyError do`、`content_security_policy do |policy|` など）: `# @type self: ::Klass`（共有 Concern では `::ApplicationController & ::Concern`）
  - 対象の型定義がない場合、行末にすでにコメントがある場合、関連拡張ブロック内の 1 行 `def` の場合は書き換えません。
    scarp を使う場合は、アプリのファイルへのリンクと書き換え後のファイルを置いた一時ディレクトリで実行します。
- **コントローラマクロのラムダ**
  `rate_limit`（`by:`、`with:`）、`protect_from_forgery`・`content_security_policy`・`allow_browser`（`if:`、`unless:`、`block:`）、`etag` のブロックやラムダがコントローラを self として検査されるよう、コントローラごとにオーバーロードを生成します（Symbol を渡す形式も別オーバーロードとして定義します）。
- **`belongs_to` のデフォルト値**
  `belongs_to :account, default: -> { board.account }` の `default:` ラムダがレコードを self として検査されるよう、その関連専用のオーバーロードを追加します。
- **private な定数**
  `private_constant` で非公開にされた定数は起動したアプリの一覧に現れないため、ソースコードから読み取り通常の定数として出力します（RBS に private 定数がないため、Steep 上ではクラス外からの参照も許可されます）。

### Steep が追えない記述

スケルトンで正確に構造を記述しても、Steep の仕様上、以下の記述では診断が出ることがあります。

- 関連ブロック内の 1 行 `def` など、sigfactory がコメントを補わないブロック内の `def`（外側のクラスのメソッドとみなされます）
- スコープ本体のようにクラス本体に書いたラムダ（クラスが self になります）
- `new(*values)` や `new(**hash)` のように、必須引数へスプラット展開して渡す呼び出し

Rails の RBS コレクションを入れたサンプルアプリでは、このうち 1 件が出ます。

```
app/models/concerns/labelled.rb:8:30: [error] Type `singleton(::ApplicationRecord)` does not have method `order`
```

## 機能別の処理内容

Rails の機能系統ごとに、sigfactory が生成する内容と、厳密に型が付くか `untyped` になるかをまとめた表です。
「正確」とは、誤った呼び出しを Steep がエラーにし、正しい呼び出しを受け入れることを意味します。

| 機能 | sigfactory が生成する内容 | 正確か untyped か |
|---|---|---|
| カラム | カラムごとのリーダー、ライター、`x?`、変更追跡メソッド | 正確。JSON・シリアライズカラムや未対応の型は `config/sigfactory.rb` で宣言するまで `untyped` |
| カラムのない属性（`attribute`） | 上記と同じメソッドと、`new`・`update`・`assign_attributes` のキーワード引数 | 正確。クエリ条件には含めない |
| `alias_attribute` | エイリアス名のメソッドと、各種クエリ条件・代入・カラムリテラルでのエイリアス | 正確 |
| クエリ条件（`where`、`find_by`、`exists?`、`rewhere`、`destroy_by`、`where.not`） | カラムおよびエイリアスごとの型付きキーワード引数 | 正確。生 SQL、ネストした条件、文字列キーは `untyped` |
| `first`、`last`、`take` | モデル、リレーション、コレクションプロキシ上のメソッド | 件数なしではレコードか nil、整数の件数ありではレコードの配列 |
| `find_signed` | モデル、リレーション、コレクションプロキシ上のメソッド | レコードか nil。署名付き ID は untyped のまま |
| カラム名指定（`order`、`pluck`、`pick`、`select`、`group`、`calculate`、`maximum`） | カラムおよびエイリアスごとのシンボル | 正確。文字列は検査しない |
| ライターを経由しない更新（`update_columns`、`update_column`、`increment!`、`toggle!`） | カラムごとのキーワード引数またはシンボル（`increment` と `toggle` は任意の属性を受け取る） | カラムは正確。未リリース版では Rails 8.1 以降の `update_column`・`update_columns` で `touch:`（`untyped`）にも対応 |
| `in_batches`（未リリース版） | モデル、リレーション、関連プロキシ上のメソッド | ブロックなしでは `BatchEnumerator` を返し、ブロックありではバッチごとにモデルのリレーションを渡す |
| `find_each`、`find_in_batches`（未リリース版） | モデル、リレーション、関連プロキシ上のメソッド | ブロックありではモデルのレコードを 1 件ずつ(`find_each`)、またはバッチごとにその配列(`find_in_batches`)を渡し、nil を返す。ブロックなしでは、ブロックが受け取るものの `Enumerator` を返す。アプリがどちらかを定義し直していれば `untyped` のまま |
| 関連 | リーダー、ライター、`build_x`、`create_x`、`x_ids` と、`includes`・`joins`・`where.missing`・`where.associated` のシンボル | 正確。ポリモーフィック関連は `untyped` |
| 関連拡張（`extend:` またはブロック） | プロキシと拡張モジュールの交差型を返すリーダー | リーダー上は正確。`where` などでチェーンしたリレーションでは拡張メソッドが引き継がれずエラーになる |
| enum | 述語メソッド、`!` メソッド、スコープ、カラム値としてのラベル | 正確 |
| スコープ | モデル・リレーション・プロキシ上のメソッドと、`_Scope_<name>` インターフェース経由のブロック内メソッド | 引数は `untyped`。スコープからチェーンしたリレーションではブロック内メソッドが引き継がれずエラーになる |
| Rails が生成するメソッド（`has_secure_password`、`has_secure_token`、`accepts_nested_attributes_for`、`delegated_type`、ストアアクセサ、添付、`thread_mattr_accessor` など） | Ruby から取得した引数を持つ各メソッド | 戻り値は `untyped` |
| `delegate_missing_to` | 単一モデルへの関連の場合、委譲先モデルの public メソッドのうちレコード自身が持たないもの | 戻り値は `untyped`。それ以外の委譲先は宣言せず、`sigfactory untyped` に表示 |
| リレーション・プロキシ上のモデルクラスメソッド | アプリのファイルが定義した public クラスメソッドと、`find_by_password_reset_token` など Rails がそのモデル専用に定義するメソッド | `untyped` |
| テーブルのないモデル | クエリメソッド | `untyped`（`sigfactory untyped` に表示） |
| ルートヘルパー | Rails が組み込む先、`Rails.application.routes.url_helpers`、結合・システムテストでの `_path`/`_url` ヘルパー、エンジンのコントローラを含む `main_app`、`polymorphic_url`/`polymorphic_path`（`edit_`・`new_` を含む） | 戻り値は `String`、引数は `untyped` |
| `ActionController::Base` などアプリが継承する Rails クラスに gem が組み込んだモジュール | 対象クラスへの `include`/`extend` と、型定義がない場合のモジュールスケルトン | モジュールのメソッドは `untyped` |
| `config.app_version = ...` などの `Rails.application.config` 設定 | Rails の RBS に宣言がない場合、`Rails::Application::Configuration` にリーダーとライターを追加 | `untyped` |
| メーラー | クラスメソッドおよび `with` 経由の各アクション | 戻り値は配送オブジェクトと `Mail::Message` の交差型、引数は `untyped` |
| `CurrentAttributes` | public インスタンスメソッドをクラスメソッドとして宣言 | `untyped` |
| アプリのその他のクラス・モジュール | スケルトン（スーパークラス、ミックスイン、定数、引数付きの各メソッド） | 構造は正確、型はすべて `untyped` |
| `record[:name]` と `read_attribute` | Rails の RBS に加えては生成しない | `untyped`（独自の `select` でスキーマ外の属性を取得できるため） |
| `Steepfile` の検査対象でオートローダーが読まないコード（テストなど） | ソースから生成したスケルトンと、テストを self とする `test`・`setup`・`teardown` ブロック | ソースで確定する範囲の構造は正確、型はすべて `untyped` |
| イニシャライザや `Steepfile` 対象外の手動 `require` ファイル | 生成しない | 読み取らない |

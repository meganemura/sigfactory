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
  呼び出しがクラスの宣言に届くので、リファクタリングの道具がたどれます。
  そういうモジュールがあるモデルでも、`_Record` に残すのはモジュールの本文が呼べるものだけで、ほかはモデル自身に宣言します。
  `included` ブロックではモデル自身が self になるため、そこで定義したスコープからクエリメソッドを呼べます。
  モジュールの他のメソッドでもモデルが self になるため、モデルの private メソッドも呼び出せます。
  複数のモデルだけから `include` されるモジュールでは、すべてのモデルで定義が一致するレコードメソッド（共通の関連など）を `<Module>::_Shared` にまとめて self 型に加え、`self.class` でもクラスメソッドを呼べるようにします。
- **interface の後ろに立つクラス**
  interface は構造的な型なので、interface を通る呼び出しをたどる道具(名前の変更など)は、そのメソッドを持つどのオブジェクトもレシーバーになりうると考えるしかありません。
  `<Module>::_Shared` を持つモジュールは、それを `include` したモデルのどれかの上で動きます。
  起動したアプリが、そのモデルだけがモジュールを組み込んでいると答えたときは、`sigfactory check` がモジュールの各 def の self をそれらのユニオンとして読みます(def の行の末尾に `# @type self: ::Coupon | ::Customer` を足すので、行はずれません)。
  そこでの呼び出しは、各モデル自身のメソッドに届きます。
  シグネチャだけでアプリのコードを読む道具にはこの書き足しが見えないので、interface にもモデルを `%a{implemented_by: ::Coupon, ::Customer}` という注釈で書き出します。
  行を保存する前のレコードの型 `<Model>::_Unsaved` には自分のクラスがないので、後ろに立つクラスを同じ注釈 `%a{implemented_by: ::Order}` で書き出します。
  どちらでも、レシーバーはどれも、書き出したクラスかそのサブクラスのオブジェクトです。
  一覧は正確なときだけ書き、ライブラリのクラスにもモジュールが組み込まれているときは、どちらも書きません。
  どちらも、保存済みのレコードやモデル自身のコードの検査は変えません。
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

読み込み済みの RBS に宣言がないことのあるライブラリのメソッドについて、sigfactory はいくつかの型を、確かめたときのメソッドの本体とともに同梱しています。
いまは `ActionController::StrongParameters#params` が `() -> ::ActionController::Parameters`、コントローラの `flash` が `() -> ::ActionDispatch::Flash::FlashHash`、`session` が `() -> (::ActionDispatch::Request::Session | ::Rack::Session::Abstract::SessionHash)`、`ActionController::Metal#request` が `() -> ::ActionDispatch::Request`、`ActionController::Metal#response` が `() -> ::ActionDispatch::Response`、`ActiveModel::Validations#errors` が `() -> ::ActiveModel::Errors` です。
セッションはリクエストの `Session` か、コントローラのテストの `ActionController::TestSession` で、後者は `SessionHash` のサブクラスです。
`ActionDispatch::TestProcess` と `ActionView::Helpers::ControllerHelper` の `flash` と `session` も同じ型です。テストではこの 2 つがコントローラより先にその名前を答えるためです。
起動したアプリは、そのメソッドのどの本体を持っているか、そしてクラスがその名前をその本体で答えるかを報告します。
両方が成り立つときだけ、スケルトンにその型を書きます。
そうでなければメソッドは `untyped` のままで、`sigfactory untyped` が何が違うかを示します。
本体が違うなら sigfactory を更新し、アプリや gem のモジュールが先にその名前を答えるならアプリ自身の RBS ファイルでメソッドを宣言してください。
RBS コレクションがそのメソッドを宣言しているアプリでは、コレクションの型をそのまま使います。

`request` と `response` は `@_request` と `@_response` を読む Ruby 自身のアクセサで、Action Pack がリクエストを振り分けるときにそこへ書きます。
型はそこに書かれたものの型なので、起動したアプリがそのメソッドをいまもそのアクセサだと答え、アプリの検査するコードのどのファイルもその変数に書かないとき(`=`、`||=`、名前をリテラルで渡す `instance_variable_set`)だけ、型を書きます。
渡されたものをそこへ書く Action Pack の公開メソッドを、どのファイルも呼ばないことも条件です。
`request` では `set_request!`、`request=`、`dispatch`、`response` では `set_response!`、`response=`、`dispatch` です(名前で、または名前をリテラルで渡す `send`、`public_send`、`__send__`、`method` で)。
コントローラとビューの `flash` と `session` はコントローラの request を読むので、書き込みや呼び出しで `request` が `untyped` になるところでは、これらも `untyped` になります。
`errors` は値を `@errors` にとっておくので、検査するコードのファイルが同じやり方で `@errors` に書くところでは `untyped` になります。
ただし、クラスの本体か def の中で self に書く値が、その変数を読むライブラリのクラスやモジュールのオブジェクトに届かないときは、どの変数でも数えません。
届かないのは、そのクラスとその下のどのクラスも、検査するコードで Object か、そこへ続くアプリのクラスのほかにスーパークラスを書かず、読む側へ続かないアプリのモジュールのほかは混ぜず、起動したアプリもそう答えるときです。
そのオブジェクトはライブラリのメソッドを答えないからです。
振り分けの前は `nil` を返すので、この型はコントローラがリクエストの中で request を読むことを前提にしています。
`sigfactory assumed` は、アプリが受け取るそういう型ごとに、その前提の文を出します。

メールボックスでは、`inbound_email` が `() -> ::ActionMailbox::InboundEmail`、`mail` が `() -> ::Mail::Message` です。
`inbound_email` は、メールボックスが `new` で受け取って持つ `@inbound_email` を読む Ruby 自身のアクセサです。
`mail` はそれに `mail` を呼ぶ `delegate` の行で、ソースを `Mail.new` で一度だけ解析します。
そのため、アプリの検査するコードのファイルが `@inbound_email` に書くときは、どちらも `untyped` になります。
別のクラスで同じ名前の変数に書き込む `show` を呼んでも、メールボックスの型は残ります。
`sigfactory assumed` は、Action Mailbox が振り分ける inbound email でメールボックスを作ること、アプリが inbound email の `@mail` に書かないことを前提として出します。

メーラーでは、`message` が `() -> ::Mail::Message`、`mail` が `(?untyped headers) ?{ (untyped) -> untyped } -> ::Mail::Message` です。
`message` は `@_message` を読む Ruby 自身のアクセサで、メーラーは `initialize` で作った `Mail.new` をそこに持ちます。
`mail` はそのメッセージを埋めて返します。
アプリの検査するコードのファイルが `@_message` に書くか、`process` か `message=` という名前のメソッドを呼ぶときは、どちらも `untyped` になります。
Action Mailer の `process` は、`mail` を呼ばなかったアクションのあとで `NullMail` をそこに書くからです。
`sigfactory assumed` は、アプリが `mail` と `message` をメーラーのアクションの中で読むことを前提として出します。
`deliver_now` と `deliver_later` は `untyped` のままです。
`rescue_from` のハンドラー、止められたコールバック、設定された配信のジョブが、それぞれの返す値を決めるからです。

`Rails.application` は `() -> ::Shop::Application` です。
これは起動したアプリが答える、アプリ自身の `Rails::Application` のサブクラスです。
Railties はそのインスタンスを `@application` に持ちます。
そのため、アプリの検査するコードのファイルが `Rails.application =` を呼ぶときや、`Rails` かもしれないオブジェクトの `@application` に書くときは、`untyped` になります。
そのクラスと `Rails::Application` には、起動したアプリが答えるメソッドを持つ `untyped` のスケルトンを書きます。
`sigfactory assumed` は、起動時に入れたアプリケーションがそのクラスのインスタンスのままであることを前提として出します。

`respond_to do |format|` の `format` は `ActionController::MimeResponds::Collector` です。
起動したアプリが登録しているフォーマットごとにメソッドがあるので、`format.jsno` はエラーになります。
このオブジェクトは、Action Controller が呼び出しのたびに `Collector.new` で作ります。
アプリのファイルが `Collector` という名前をシンボルや文字列で書くとき、この定数に代入するとき、このクラスに別の `new` を与えるときは、`format` は `untyped` のままです。
起動後に動くコードがコントローラーに別の `respond_to` を与えるときも同じです。
`respond_to` の戻り値は `untyped` のままです。

アプリのタイムゾーンの時刻が返す値にも型が付きます。
`Time.current` でも、時刻のカラムでも同じです。
`year`、`hour`、`to_i` などは `() -> ::Integer`、`to_date` は `() -> ::Date` です。
`strftime`、`iso8601`、`to_fs` などの書式は `::String` を返し、`past?`、`today?`、`before?` などの問い合わせは `bool` を返します。
これらの本体は Ruby 自身の `Time` と `Date` のメソッドを呼ぶので、それに誰が答えるかも起動したアプリに尋ねます。
型の根拠になるメソッドにアプリや gem が別の本体を与えたときと、`ActiveSupport::TimeWithZone` を継承するクラスがあるときは、`untyped` のままです。
`placed_at - other` は、時刻を引くと Float、期間を引くと時刻になるので、`untyped` のままです。
この型は、`Time.current` と同じく次の前提に頼っています。

#### ライブラリが持つ値についての前提

上に挙げた `Rails.application`、`request`、`response`、`flash`、`session`、`errors` の型と、`Time.zone`、`Time.current`、メーラーの `message`、Devise の `current_user` の型は、ライブラリが変数に持っている値の型です。
`format` の型は、ライブラリが定数 `Collector` に持っているクラスに頼っています。
Ruby では、どのコードからもこうした値を別の値に差し替えられます。
検査するコードが見える形で差し替えているときは、型は `untyped` のままです。
ただし、コードは何に書くのかという名前を隠すこともできます。

```ruby
Rails.public_send(writer, other)               # メソッドの名前が変数に入っている
controller.instance_variable_set(name, other)  # インスタンス変数の名前が変数に入っている
modules.first.define_method(reader) { other }  # 定数を書かずにクラスにたどり着いている
```

コードを読むだけでは、こうした書き方をすべて見つけることはできません。
コードに手がかりが残っているときは、型は `untyped` のままです。
例えば `Time.now.class.zone_default = zone` には書き込むメソッドの名前が書いてあり、`Rails.public_send("#{name}=", other)` は `application=` になるかもしれません。
それ以外の書き方について、これらの型は 1 つの前提を共有します。
名前は **library values** です。
アプリのコードも gem のコードも、ライブラリが持つ値を、書く先の名前を隠した形で差し替えない、という前提です。
対象はライブラリが持つ値だけです。
アプリ自身のクラス、定数、変数については、sigfactory はこのような前提を置きません。

- **どの型が頼っているか。** `sigfactory assumed | grep "library values"` で、アプリが受け取るそういう型を 1 つずつ表示します。
- **どれだけの呼び出しが頼っているか。** `sigfactory assumed` が出す文を `config/sigfactory.rb` に書き写すと、これらの型はすべて `untyped` になります。その前後の `sigfactory stats` の差が、この前提を必要とする呼び出しの数です。
- **前提が成り立たないアプリ。** その行を `Sigfactory.does_not_hold "library values: ..."` として残してください。

### メソッドの本体から結果の型を書く

これは既定ではオフです。
`config/sigfactory.rb` に 1 行書くとオンになります。

```ruby
Sigfactory.infer_types = true
```

オンにすると、`sigfactory rbs` と `sigfactory check` はスケルトンを書いたあと、アプリ自身のメソッドの本体と、インスタンス変数に書く値に型検査器がどの型をつけたかを聞きます。
その型を書いて、もう一度聞きます。
これを、型が変わらなくなるまで繰り返します。
こうして書いた型は、アプリが読む型定義のもとで型検査器がコードを受け入れた型です。
12 回で止め、最後の 2 回で同じだった型だけを残し、そのことを 1 行で知らせます。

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

- メソッドに型がつくのは、本体の最後と各 `return` に型があり、そのどれも全体が `untyped` や `self`・`instance`・`class`・`top`・`void`・`bot` でないときだけです。型はそれらの和です。Ruby 自身の `raise` か `fail` で終わる出口は値を返さないので、型に何も足しません。たとえば本体の最後が `raise ArgumentError if closed?` なら `nil` です。これは、スーパークラスとモジュールがすべてわかるクラスの本体に書いたメソッドと、クラスやモジュール自身のメソッドに当てはまります。モジュールのそれ以外のメソッドは `untyped` のままです。`Thread` がそのモジュールを取り込むかもしれず、`Thread#raise` は戻ってくるためです。アプリのどこかのファイルが、クラスを問わずこの名前のメソッドを定義しているか、この名前をシンボル、文字列、キーとして書いていれば、そういう出口のあるメソッドも `untyped` のままです。
- アプリが読む型定義が宣言しているメソッドは、その宣言のままです。`initialize`、ライター(`name=`)、オーバーロードのあるメソッド、アプリのファイルが 2 回定義するメソッド、ブロックの中で定義するメソッド、型定義が宣言するメソッドを上書きするメソッドも同じです。
- アプリ自身のクラスやモジュールで互いに上書きし合う同じ名前のメソッドは、全部に 1 つの型がつくか、どれにもつきません。型検査器は上書きしたメソッドを上書きされたメソッドに合わせて確かめないためです。
- インスタンス変数には、そのクラスが書く値の型の和がつきます。`initialize` が書くか、読むメソッドへのどの入り口でも先に書く場合を除いて `nil` も加わります。モジュールが書く変数、インスタンスメソッドの外で書く変数、同じ継承の並びの別のクラスも書く変数は `untyped` のままです。
- 分岐の片方に型がない値は、どこに現れても `untyped` です。`x` に型がないとき、`[1].map { c ? "s" : x }.first` に型はつきません。ハッシュリテラルの型のないキーや値も同じです。型検査器だけなら、そういう分岐を除いて `String` と答えます。
- 値の中の呼び出しが、型のない引数で複数のオーバーロードから 1 つを選んだ場合、その値は `untyped` です。型検査器はその引数が合う最初のオーバーロードを選ぶので、`value` に型がないと `Array(value)` は `Array(nil)` の空のタプルになってしまいます。
- 値が最後に取りうる値の 1 つが `untyped` なら、その値は `untyped` です。型検査器は `if x then y end` の `y` が `untyped` だと、`nil` とまとめて `nil` にしてしまいます。
- `nil?` の結果のような述語の型は `bool` と書きます。
- 結果の型を呼び出し側からつけることはありません。

同じ繰り返しで、アプリ自身の private メソッドと各 `initialize` の引数にも、届くすべての呼び出しから型をつけます。

```rbs
class ::Tally
  def initialize: (::Integer base, ?::Integer step) ?{ (?) -> untyped } -> void
  private def scaled: (::Integer | nil value, ::Integer by) ?{ (?) -> untyped } -> ::Integer
end
```

- Ruby では private メソッドを呼べるのはそのクラスのインスタンスだけなので、呼び出しはすべて型検査器が読む呼び出しです。`Tally.new(3, 2)` は引数を `initialize` に渡します。自分の `initialize` を持たないサブクラスの `new` も同じです。
- 引数の型は、すべての呼び出しが渡す値の型の和です。`nil` が加わるのは、`nil` か `nil` になりうる値を渡す呼び出しがあるときだけです。型のついた引数は本体の型づけに使われるので、次の回でさらに型がつくことがあります。
- 型のない値を渡す呼び出しが 1 つでもあれば、その引数は `untyped` のままです。引数を省いて既定値に任せる呼び出しは、その既定値を渡したものとして数えます。`def pack(size = 1)` なら `1` です。`Current.user` のようにリテラルでない既定値は、アプリの中で型検査器がその型を決められれば、その型を渡したものとして数えます。既定値が配列やハッシュのときは、`untyped` のままです。スプラット・キーワードのスプラット・`...` で渡す呼び出しがあるとき、型検査器が読んだ呼び出しが 1 つもないとき、型検査器の知らない道で届きうるときは、そのメソッドの引数はすべて `untyped` のままです。知らない道とは、検査するコードのどこかにある名前のシンボルや文字列(`before_save :pack`)、そのクラスの中で名前がリテラルでない `send` や `method`、そのインスタンスかもしれない値への `send`、型検査器が解決できなかった同じ名前の呼び出し、上か下にある同じ名前のメソッドです。ヘルパーモジュールのメソッドは、テンプレートを検査しないあいだは `untyped` のままです。
- `new` の呼び出しを型検査器が解決しないまま作られうるクラスの `initialize` は `untyped` のままです。どこかにある型のない値への `new`、そのクラスの `Class.new`、`allocate`、モジュールや `Data`・`Struct` のクラスの `initialize`、ライブラリのクラス(モデル、コントローラ、ジョブ、例外など)を継承するクラス、自分で `new` を定義するクラス、`super` で届きうるサブクラスの `initialize` がそうです。
- 残りの引数(`*names`、`**options`)は、本体がリストを順に読むか、大きさを聞くか、スプラットで渡すだけなら、すべての呼び出しが渡す値のクラスを要素の型にします。
  本体が変更する、キーで読む、まるごと渡す残りの引数は `untyped` のままです。スプラットや、リスト、ハッシュで渡す呼び出しがあるときも、値のクラスが複数あるときも `untyped` のままです。本体が値を位置で読むことがあり、全体に 1 つの型をつけるとその本体がエラーになるためです。
- モデルの `delegate` の行が作るメソッドは、呼び出す先が起動したアプリからわかるとき、その先のメソッドと同じ引数を受け取ります。`delegate :email, to: :customer` なら `def email: () -> ::String` です。`allow_nil: true` のときは、渡す先が nil なら何を渡しても nil が返るので、どんな引数も受け取ります。
- ブロック引数は `untyped` のままです。[必要なメソッドの interface](#本体が必要とするメソッドの-interface-を引数につける) はつけられます。
- アプリの public メソッドの引数には、検査するコード、テンプレート、テスト、スクリプトの呼び出しがすべて渡す値の型がつきます。ほかの何かがそのメソッドを動かしうるときは、`untyped` のままです。Rails が名前で呼ぶとき、ライブラリが合う引数でその名前を呼ぶか、名前をシンボルや文字列で持つとき、検査しないファイルに名前があるときです。前提が 1 つあります。ライブラリは名前を部品から組み立てて呼ばない、というものです。`sigfactory assumed` が、この前提をこうした引数の数と一緒に出力します。`Sigfactory.does_not_hold` で取り下げられます。gem には誰も読んでいない呼び出し側があるので、gem の public メソッドの引数は `untyped` のままです。

`untyped` のまま残ったメソッドと変数は、`sigfactory untyped` が理由とともに示します。
型は `.sigfactory/results.json` に、それが依存するもの(facts、アプリ自身の型定義ファイル、`Steepfile`、コレクションのロック、検査対象の各ファイル、sigfactory 自身のコード)から作ったキーとともに保存します。
どれも変わっていなければ型検査器には何も聞きません。
このファイルは [facts と同じく](../commands/README.ja.md#facts-と-git) git に入れないキャッシュです。
なければ `sigfactory check --frozen` がラウンドをもう一度行い、その結果とコミット済みのシグネチャを比べます。
1 回の繰り返しは、検査対象の全ファイルの型検査 1 回で、scarp で検査するアプリでも Steep を使います。
scarp はまだ `@x ||= value` の書き込みの型も、型のない引数がどのオーバーロードを選んだかも返さないためです。
オープンソースの Rails アプリ 2 つでは、34 秒(3 回)と 171 秒(5 回)かかりました。

#### ライブラリが呼ぶ名前についての前提

ほかのコードがもう一度定義するかもしれないメソッドは、`untyped` のままです。
コードが計算した名前でメソッドを呼ぶ行は、メソッドを定義するメソッドを呼ぶかもしれません。
そういう行が 1 つあるだけで、アプリのメソッドはほとんどすべて `untyped` になります。
そこで sigfactory は、その行が呼びうる名前を調べます。

```ruby
class Page
  def self.load(rows, side) = rows.public_send(side)
  def self.top(rows) = load(rows, :first)
end
```

アプリの中で `load` を呼ぶコードは、どれも `:first` と書いています。
だから、この `public_send` は `first` だけを呼ぶものとして数えます。
ライブラリも、受け取ったオブジェクトのクラスを通して `load` を呼べます。
sigfactory は bundle の Ruby ファイルを読み、そういう呼び出しを探します。
見つけるのは、`load` と書いてある呼び出しと、名前を定数、グローバル変数、クラス変数から取る呼び出しです。
一方で、`load` という名前を引数やオブジェクトで受け取る呼び出しや、実行中に組み立てる呼び出しは、どのファイルを読んでも分かりません。
これらについて、メソッドの本体から書く型は 1 つの前提を共有します。
名前は **library names** です。
そういう呼び出しが `side` に渡す名前は、アプリ自身のコードが渡す名前のどれかである、という前提です。

- **どこで使っているか。** `sigfactory assumed | grep "library names"` で、アプリの中のそういう行を 1 つずつ表示します。メソッドの本体から書いた型のうち、最大でいくつがこの前提に頼っているかも表示します。
- **どれだけの呼び出しが頼っているか。** その文を `config/sigfactory.rb` に `Sigfactory.does_not_hold "library names: ..."` と書き写すと、その行はどの名前も呼びうるものとして数えます。その前後の `sigfactory stats` の差が、この前提を必要とする呼び出しの数です。
- **前提が成り立たないアプリ。** その行をそのまま残してください。

### 本体が必要とするメソッドの interface を引数につける

本体からの型づけがオンのとき、`SIGFACTORY_INTERFACES=1` を指定すると、型のない引数に、本体が必要とするメソッドを並べた RBS の interface をつけます。
試行中なので、既定ではオフです。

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

interface は呼び出し側への要求です。
`name` を持たない値を渡すと、`heading` は例外になります。
`Greeting.new.heading(Order.new)` は、`sigfactory check` で ``Cannot pass `Order` as `person`: `Greeting#heading` needs a value that answers `name` `` というエラーになります。
Steep だけで検査すると、値が `::Sigfactory::_Needs_name` に合わないというエラーになります。
interface はクラスを決めず、`person` が何かも述べないので、ほかの値にここから型がつくことはありません。
interface のメソッドは、どんな引数も受け取って `untyped` を返します。

- 数えるのは、例外なしに終わる実行のすべてで、渡された値に対して呼ばれるメソッドだけです。片方の分岐、`||=` の右辺、`rescue` に守られた場所の呼び出しは数えません。引数の変数が別の値になりうる場所より後の呼び出しも数えません。ブロックの中の呼び出しを数えるのは、`tap`、`then`、`yield_self`、`Mutex#synchronize`、Active Record の `transaction` のように、ブロックを 1 回だけ動かしてから戻るメソッドのときだけです。
- `nil` と `false` は別に追います。`opening` のように本体が `nil` を受け入れるなら、型も `nil` を受け入れます。
- アプリの別のメソッドへ渡すだけの引数には、渡した先のメソッドが必要とするものがつきます。
- `to_s` のようにどのオブジェクトも答えるメソッドは除きます。メソッドが 1 つも残らない引数は `untyped` のままです。必要なメソッドのほかに本体がそうしたメソッドも呼ぶときは、型は `(::Sigfactory::_Needs_name & ::Object)` になります。
- `def greeting(name) = "Dear #{name},"` のように、本体のどこも何も求めない引数は、どんな値も受け入れます。型の書き方は 2 通りです。`"Dear #{name},"` が `to_s` を呼ぶように、どのオブジェクトも答えるメソッドを本体が呼ぶときは、そのメソッドの interface になります (`def greeting: (::Sigfactory::_Needs_to_s name) -> ::String`)。`BasicObject` には `to_s` がなく、それ以外の値はすべて合います。`def opening(formal) = formal ? "Good evening" : "Hi"` のように、本体が値に対して何も呼ばないときは `top` になります。どちらも見つかった型ではないので、クラスや interface とは合わせて数えません。`.sigfactory/results.json` の行に `"any": true` がつき、書いた型が `takes` に入り、`sigfactory rbs` はその数を出力します。sigfactory が追いきれなかった引数は `untyped` のままです。型を書くと検査器の指摘が増える引数も `untyped` のままで、行には `"any": true` だけがつきます。どの道でも通る場所だけでなく、すべての読み取りを調べます。値を条件にする、そのまま返す、どのオブジェクトも答えるメソッドを呼ぶ、文字列・数・レコードとの比較の右辺に置く、どんな値も受け入れるアプリのメソッドへ渡す、のどれかだけなら、何も求めていないと判断します。`token.is_a?(String) && token.start_with?("wb")` のように先にクラスを確かめる本体も、どんな値も受け入れます。確かめた後の部分が動くのは、String のときだけだからです。`raise ArgumentError unless name.is_a?(String)` のように本体が自分で値を断るときは、そこに型を書けるので、どんな値も受け入れるとは判断しません。値を保存する場合や、ライブラリやブロックへ渡す場合は、判断しません。この数が示すのは、一部のオブジェクトにしかないものを本体が求めていないことで、どんな値でも例外が起きないことではありません。`Integer(name.to_s)` は `name` に何も求めませんが、`"x"` を渡すと例外になります。
- ある道でだけ、または別の引数の値によって多くを求める本体には、[オーバーロード](#ある道でだけ多くを求める本体)がつきます。
- 対象は、何が動くかがコードから決まるメソッドです。同じ名前の別のメソッドが定義されうるときは、引数は `untyped` のままです。上か下のクラスのメソッドが代わりに答えうるときは、そのすべてが必要とするものだけがつきます。

最後に決めるのは呼び出し側です。
sigfactory は interface なしとありの両方でコードを検査し、増えた行の 1 つずつについて、実行されれば必ず例外になる呼び出しかを確かめます。
次のすべてを満たす呼び出しだけを、必ず例外になると判断します。

- 渡した値が `nil`、`true`、`false` のどれかであるか、アプリ自身のクラスのオブジェクトです。そのクラスには子クラスがなく、`ActiveRecord::Base` のほかにライブラリの親クラスもありません。`nil` かもしれないしオブジェクトかもしれない値は、確実ではありません。
- 渡した値は、呼び出しの場所に、リテラル、`self`、インスタンス変数、`Order.new`、アプリ自身のメソッドの呼び出し、またはそれらだけを持つローカル変数として書かれています。配列やハッシュの要素は、確実ではありません。検査器は、要素を書いたときの型を持ち続けるからです。
- 本体が必要とするメソッドを、シグネチャに出ない方法で値に足しうるコードがありません。`def row.name`、実行中の `extend`、`method_missing` などがその方法です。
- 本体はそのメソッドをほかの何よりも先に呼ぶので、それより前に実行が終わることはありません。
- 本体が必要とするメソッドの中に、`transaction` のように、シグネチャがブロックなしの呼び方を 1 つも持たないものはありません。検査器はそうしたメソッドを interface のメソッドとして認めないので、それを持つ値までエラーにするからです。`nil`、`true`、`false` には関係しません。
- 呼び出しは、テスト、`rescue` に守られた場所、何かを呼ぶ `ensure` のある場所、Ruby 自身のコレクションと relation の繰り返し以外のブロックの中にはありません。後から動くメールやジョブの呼び出しでもありません。

`heading(Customer.find_by(id: 1))` のように、`nil` を受け取らない本体へ `nil` かもしれない値を渡す呼び出しは、ほかの呼び出しについて何も述べません。
このときは、引数を `nil` も受け取る `::Sigfactory::_Needs_name?` にします。その呼び出しは、顧客が見つからなければ例外になりますが、検査では何も報告しません。`heading(order)` は今までどおりエラーになります。

ほかの条件が 1 つでも欠ければ、その interface を外し、引数を `untyped` に戻します。
このため、オンにした `sigfactory check` で増えるのは、必ず例外になる呼び出しの報告だけです。
さらに、普通の `steep check` が読むのと同じように、シグネチャだけでも検査します。その検査でだけ出るエラーがあれば、その interface も外します。

`.sigfactory/results.json` の `interfaces` に、引数ごとに必要なメソッドか、つかない理由が入ります。
クラスは分からないままなので、`sigfactory untyped` は今もこれらの引数を挙げます。
`sigfactory stats` は、これらの引数への呼び出しを型のついた呼び出しには入れず、`interface only` の行に分けて数えます。

#### Active Record が受け取るクラス

```ruby
class Basket
  def place(customer) = Order.create!(customer: customer, note: customer.email)
end
```

```rbs
def place: (::Customer customer) ?{ (?) -> untyped } -> (::Order & ::Order::_Unsaved)
```

この場合はクラスが分かります。
`Order` は `belongs_to :customer` を宣言しています。その書き込みメソッドは、`Customer`、`nil`、`false` 以外の値を受け取ると、何も書き込まずに `ActiveRecord::AssociationTypeMismatch` を起こします。
`nil` と `false` には `email` がないので、`Customer` 以外の値を渡した `place` の呼び出しが戻ることはありません。
`Basket.new.place(Coupon.new)` は ``Cannot pass `Coupon` as `customer`: `Basket#place` needs a value of class `Customer` `` というエラーになります。

- 数えるのは、`order.customer = value` と、`new`、`create`、`create!`、`assign_attributes`、`update`、`update!` に書いた `customer:` です。メソッドの場合と同じく、本体のどの実行でも通ることが条件です。呼び出し側の条件も同じです。
- 対象は、クラスが 1 つに決まる `belongs_to` だけです。ポリモーフィックな関連はどのレコードも受け取り、`has_one` は別の関連を経由することがあります。`where(customer: value)` のような検索は、キーや配列も受け取ります。
- `customer=` に答えるメソッドは、起動したアプリに聞きます。モデル自身とその下のすべてのモデルで、同じクラスの `belongs_to` のために Active Record が書いたメソッドでなければなりません。下のモデルは `belongs_to :customer, class_name: "Coupon"` と宣言し直せますし、`composed_of :customer` は自分の書き込みメソッドに置き換えます。テストの中のクラスのように、コードにだけ現れる下のクラスがある場合も対象外です。
- ほかのクラスのふりをするオブジェクトを作るクラスを、アプリのコードが名指ししていないことも条件です。Ruby 自身の `is_a?` を持たないクラスの一覧は、起動したアプリから取ります。`ActiveSupport::Deprecation::DeprecatedObjectProxy` がその例です。
- 呼び出しから書き込みメソッドまでの間にある Rails のメソッドは、sigfactory が確認した版でなければなりません。アプリ自身のコードがその間に入る場合も対象外です。モデル自身の `customer=` や `initialize`、それを持ち込みうるモジュール、アプリのクラスが定義した `is_a?` がその例です。
- `def place(customer) = Order.create!(customer: customer)` のように、本体が `nil` と `false` も受け入れるときは、型は `(::Customer | false)?` です。RBS の `create!` は `false` を受け取らないので、このメソッドには[本体のためのオーバーロード](#ある道でだけ多くを求める本体)もつきます。
- 本体がほかにも必要とするメソッドのうち、クラスのシグネチャに出ていないものは、`(::Customer & ::Sigfactory::_Needs_shoe_size)` のように並べて書きます。
- 呼び出し側の都合でクラスを外すときは、本体が呼ぶメソッドの interface を改めて確かめます。
- クラスがついた引数なので、その引数への呼び出しは型のある呼び出しとして数えます。`sigfactory rbs` は、こうした引数の数も出力します。

#### 渡した先が受け取る型

```ruby
class Signup
  def generate!(name:, email: nil) = Customer.create!(name: name, email: email)
end
```

```rbs
def generate!: (name: ::String, ?email: ::String?) ?{ (?) -> untyped } -> (::Customer & ::Customer::_Unsaved)
```

`generate!` は `name` をそのまま渡すだけなので、`Customer.create!` が `name:` に受け取るものが、`generate!` の受け取るものです。
`SIGFACTORY_INTERFACES=1` を指定すると、アプリのこうした引数に、渡した先の型をつけます。
要求の中身は interface と違います。
interface のメソッドを持たない値を渡した呼び出しは例外になりますが、`create!(name: :aki)` は、Active Record が Symbol を String に変えるので動きます。
それでも `sigfactory check` は `create!` のこの呼び出しをエラーにします。`generate!` につく型は、それと同じことを述べるだけです。
[Lean の証明](../../verification/interface_parameters/HandedOn.lean)では、値が渡した先の受け取るものであるとき、かつそのときに限り、メソッドの呼び出しが渡した先のシグネチャを守ることと、それより広い型では守れないことを示しています。

- 引数の読み取りはすべて、呼び出しの引数でなければなりません。位置引数でもキーワード引数でもかまいません。変数への書き込みがあってもいけません。`name || "Guest"` もこの読み取りに含めます。`nil` と `false` 以外の値はそのまま渡り、`nil` と `false` は受け取れるようにします。引数にメソッドを呼ぶ、条件にする、文字列・配列・ハッシュに入れる、そのまま返す本体には、この型はつきません。型が述べるのは呼び出し側が渡してよいもので、本体が持っているものではないからです。
- 本体のどの実行でも、その型の場所へ渡さなければなりません。渡す場所によって型が違うときは、ほかのすべてが受け取る型があれば、それをつけます。
- 型は、その場所について検査器が述べたものです。モデルのメソッドでは、呼び出しの形が合いうるオーバーロードが受け取る型の和です。型が `untyped` の場所と、型変数、Proc、レコード型を含む場所からは、型をつけません。配列やハッシュの中身は `untyped` でもかまいません。たとえば `Order.where(customer: x)` は、中身を問わないハッシュも受け取ります。
- 配列、ハッシュ、文字列の中身は、渡した先に届くまでに変わることがあります。配列が配列であることは変わりません。そこで `::Array[::String]` と書くのは、`def named(names) = Customer.where(name: names)` のように、渡す前にほかの処理が何も動かないときだけです。それ以外の本体では `::Array[untyped]` とし、`"paid"` は `::String` とします。
- 既定値は、その型のリテラルでなければなりません。`def generate!(name: nil)` は、`nil` を受け取らない場所へ `nil` を渡すので、`name` は `untyped` のままです。
- どの部分もその型でない値を渡す呼び出しは、その値を渡した先に直接書いたときと同じく、エラーになります。`Signup.new.generate!(name: 7)` は ``Cannot pass `Integer` as `name`: `Signup#generate!` needs a value of type `String` ``、`Customer.create!(name: 7)` は `Customer.name takes String, not Integer.` です。Active Record が String に変える `:aki` も同じです。
- 検査器がエラーにする呼び出しがそれ以外なら、型を外し、エラーは出しません。`nil` を渡しうる呼び出し、その型の値も入りうる型の値を渡す呼び出し、テストの中の呼び出し、起きた例外を周りのコードが受け取る呼び出しがこれにあたります。
- Rails アプリではないプロジェクトでは、つけません。ライブラリのシグネチャが、動く値までエラーにすることがあります。アプリならそれが呼び出し側に出ますが、gem の呼び出し側は手元にないからです。
- `sigfactory rbs` はこうした引数の数を出力します。`.sigfactory/results.json` では、引数が必要とするものの中に、先頭に `=` をつけた型が入ります。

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

変数を読むことを、引数を読むこととして数えます。
次の3つの場合があります。

- **値を入れた実行の中で、その値を使う場合**です。
  `receipt` がこれに当たります。
  `attr_reader` を通しても、自分のメソッドを呼んだ先でも、`Import::Avatar.new(user).attach` のようにその場で作ったオブジェクトの中でもかまいません。
  意味はほかの interface と同じで、そのメソッドを持たない値を渡した呼び出しは、正常に終わりません。
- **クラスのどのメソッドも、変数に何も求めない場合**です。
  引数はどんな値でも受け取ります。
  そのような引数と同じ型、つまり `top` か、どのオブジェクトも持つメソッドだけの interface を書きます。
- **オブジェクトの別のメソッドだけが使う場合**です。
  `from_address` がこれに当たります。
  `EmailSettings.new(nil)` は例外を出さないので、言えることは弱くなります。
  そのような値で作ったオブジェクトには、正常に終わらない public メソッドがある、という意味です。
  interface には、それぞれの public メソッドが必ず呼ぶメソッドを書きます。
  `sigfactory check` がこれを理由に呼び出しを報告することはありません。
  ほかの値を渡すかもしれない呼び出しがあれば、interface のほうを外します。
  `sigfactory rbs` が個数を表示し、`.sigfactory/results.json` では `kept` の印が付きます。

どの場合も、変数に届く書き込みがその1つだけであることが条件です。
クラス自身、上と下のクラス、取り込んだモジュール、属性の writer、コードが計算した名前による書き込みを調べます。
`initialize` 以外のメソッドが値を入れた場合は、ほかのコードが動く前の読み取りだけを数えます。
そのコードが、同じオブジェクトで同じメソッドをもう一度実行するかもしれないからです。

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

`label` は、どの道を通っても `special?` と `title` を呼びます。
そのため、呼び出し側が渡す値に必要なのはこの 2 つです。
本体は `author` も呼びますが、interface には入っていません。
どの道で呼ぶかを、型では書けないからです。
最後のオーバーロードは、この本体のためにあります。
型検査器は、本体を読むときはすべてのオーバーロードを合わせて引数の型を決めるので、本体の中の `book` は `untyped` になります。
呼び出し側には、引数に合う最初のオーバーロードを当てはめます。
`for_the_body_alone` は、決して返らないことを表す型 `bot` の別名です。
ブロックのない呼び出しも、型の分かる値を返すブロックを渡す呼び出しも、このオーバーロードには合いません。
値が `untyped` のブロックは合うので、そのような呼び出しでは `book` について何も言いません。
Steep も scarp も同じように読みます。

`line` に著者が必要なのは `full` が真のときだけで、`full` の値はたいていの呼び出しで分かります。
そこで、著者のないページを渡す `line(page)` は通り、`line(page, full: true)` は `` `Shelf#line` takes no such call: `book` has to be a value that answers `title`, and `author` too when `full` is true `` というエラーになります。
次の両方を満たす引数を、このような切り替えの引数として扱います。

- 本体がその引数だけを条件にして分かれ(`if full`、`full && ...`、`return unless full`)、メソッドの中でその名前に別の値が入りません。
- その引数自身には interface がつかず、別の省略できる位置引数の後ろにある省略できる位置引数でもありません。

`true` か `false` か検査器に分からない値を渡す呼び出しでは、両方の道に必要なものを値が持っている必要があります。
それで正しいかもしれない呼び出しがエラーになるときは、切り替えの扱いをやめ、どの道でも必要なものだけを引数につけます。

`book.author if full` のように、切り替えの引数の値によっては本体が何も求めないことがあります。
そのときに動く読み取りをすべて追えたら、その値のオーバーロードに `top` か、どのオブジェクトも答えるメソッドの interface を書きます。
追えなかったときは `untyped` と書き、その引数は型のない引数として数えます。
ブロックを受け取るメソッドで、本体のためのオーバーロードがついた引数も、型のない引数として数えます。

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

RSpec はサンプルグループ(`describe`・`context` と、その `x`・`f` つきの形。`RSpec.` があってもなくても)のブロックを新しいクラスの上で動かし、その中の example・フック・`let` のブロックをそのクラスのインスタンスを self にして動かします。
オートローダーが読み込まないチェック対象のファイルでは、sigfactory はグループごとに 1 つのクラス `Sigfactory::Specs::<パス>L<行>` として読みます。
親は外側のグループで、いちばん外側では `RSpec::Core::ExampleGroup` です。
グループの中の `def` と、`let`・`let!`・`subject` の名前は、そのクラスの型なしのメソッドになるので、ヘルパー名の打ち間違いは書いた場所で報告されます。
sigfactory はグループの DSL をそのクラスの特異クラスに書き、`it`・`before`・`let` などのブロックの self をグループのインスタンスにします。
さらにグループのブロックを開く行に `# @implements` を足すので、Steep も scarp もそのブロックをクラスの本体として読みます。
ブロックを波かっこで書いたグループや `do` の後ろに同じ行で何かが続くグループ、`shared_examples` のブロック、ほかのブロックの中のグループは、これまでの self のままです。
チェック対象のファイルの一番外側の `RSpec.configure` ブロックで、`config.include FactoryBot::Syntax::Methods` のように `config.include` が定数だけを渡したモジュールは、一番外側の各グループに include されるので、どのグループもそのメソッドに答えます。
`config.include Helpers, type: :feature` のようにメタデータで選ぶモジュールは、一部のグループにしか届かないので include しません。
rspec-core は、アプリが別のフレームワークを選ばないかぎり、`RSpec::Matchers` と `RSpec::Mocks::ExampleMethods` もすべてのグループに混ぜます。
development での起動はふつうこれらを読み込みません。
そこで sigfactory は、`test/test_helper.rb`・`spec/spec_helper.rb`・`spec/rails_helper.rb` が文字列そのままで `require` するファイルと、そこから `test/` か `spec/` の下へ `require_relative` するファイルを、動かさずに読みます。
Reflect はほかの事実をすべて読んだあとで、そのうちアプリの bundle にある gem の lib のファイル(`rspec/rails` など)を require し、2 つのモジュールが答えるようになったら、アプリの外のクラスと同じように型なしで書きます。
アプリのファイルと Rails のファイルは require しません。`rails/test_help` は require するとテスト用データベースのスキーマを整えるからです。
facts の `test_libraries` には、ファイルごとに、それを書いたヘルパー、gem、require しなかった理由、require が例外を出したり終了したりしたときはその例外のクラスを残します。
一番外側の各グループはこれらのモジュールを include しますが、チェック対象のファイルが `config.expect_with` や `config.mock_with` に `:rspec` 以外を書いているときはしません。
チェック対象のコードが書く名前で、そのファイルを require してはじめて答えるクラスやモジュールも、同じように書きます。
たとえば `test/test_helper.rb` が `capybara/rails` を require して `ActionDispatch::IntegrationTest` に include する `Capybara::DSL` です。
Minitest のテストでも spec でも同じです。
`be_placed` のような、RSpec が `method_missing` で答える述語のマッチャーは、これまでどおり報告されます。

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

# frozen_string_literal: true

require "test_helper"

# Arguments in a form that a library takes and its signature leaves out, and
# what a pattern says of the text it matched.
class HandedFormsTest < Minitest::Test
  def written(text, defines: ->(_) { false }) = Sigfactory::LiteralShapes.new(text, [], defines:).written

  def test_a_condition_and_its_values_as_one_list
    assert_equal "Order.where( \"note = ?\", note )\n", written("Order.where([\"note = ?\", note])\n")
    assert_equal "Order.where( \n  \"note = :a\",\n  { a: 1 } \n )\n", written("Order.where([\n  \"note = :a\",\n  { a: 1 },\n])\n")
    assert_equal "Order.where( \n  \"note = ?\", # a, b\n  1 # c,\n )\n", written("Order.where([\n  \"note = ?\", # a, b\n  1 # c,\n])\n")
    assert_equal "Order.where( \n  \"note = ?\",\n  1\n )\n", written("Order.where([\n  \"note = ?\",\n  1\n],)\n")
    assert_nil written("Order.where([\n  \"note = ?\",\n  1\n] # one\n,)\n"), "a comma on a line of its own is no Ruby"
    assert_equal "Order.where( \n  \"note = :a\",\n  a: 1 \n )\n", written("Order.where([\n  \"note = :a\",\n  a: 1,\n])\n")
    assert_equal "Order.where( \"note = ?\", 1  )\n", written("Order.where([\"note = ?\", 1,],)\n")
    assert_equal "Order.where  \"note = ?\", 1 \n", written("Order.where [\"note = ?\", 1]\n")
    assert_equal "Order.where.not( sql, *more )\n", written("Order.where.not([sql, *more])\n")
    ["Order.where([\"paid\", \"shipped\"])\n", "Order.where [\n  \"note = ?\", 1\n]\n", "Order.where([{ note: 1 }])\n", "Order.where([sql])\n", "Order.where([*list, 1])\n", "Order.where([])\n", "Order.where(%w[a b])\n", "Order.where([\"a = ?\", 1], 2)\n", "Order.select([\"a\", \"b\"])\n"].each { |text| assert_nil written(text), text }
    assert_nil written("Order.where([\"note = ?\", note])\n", defines: ->(name) { name == "where" })
  end

  # The call has a type once its argument is in the form of the signature, and
  # the nil behind it is then a refusal on another line of the def. The other
  # findings of the def go all the same.
  def test_a_nil_behind_such_a_call_costs_nothing_beside_it
    text = <<~'RUBY'
      class Chains
        def pairs(term)
          pairs = "ab".scan(/(a)(b)/).map { |a, b| a.upcase + b.upcase }
          note = Order
            .where(["note = ?", term])
            .first
            .note # wrong
          [pairs, note]
        end

        def pipe(term)
          IO.popen(["cat"]) { |out| Process.kill(:KILL, out.pid) }
          Order
            .where(["note = ?", term])
            .first
            .note # wrong
        end

        def address
          pairs = "ab".scan(/(a)(b)/).map { |a, b| a.upcase + b.upcase }
          uri = URI::HTTPS.build({ host: "shop.example", scheme: "https" })
          uri.query.upcase # wrong
          pairs
        end
      end
    RUBY
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/services/chains.rb").tap { FileUtils.mkdir_p(File.dirname(_1)) }, text)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      found = out.lines.grep(%r{\Aapp/services/chains\.rb:}).map { _1[/:(\d+):/, 1].to_i }
      allowed = text.lines.each_with_index.filter_map { |line, at| at + 1 if line.match?(/# wrong| Order$|URI::HTTPS/) }
      assert_empty found - allowed, out + err
      refute_empty found
    end
    shapes = Sigfactory::LiteralShapes.new(text, [], newer: [[[1, 0, 0, 0, 0, "a"]], []])
    assert_equal 3, shapes.others.size, "without the one kind, the other, and both"
  end

  def test_the_parts_of_an_address
    assert_equal "URI::HTTP.build({ host: name, userinfo: nil, port: nil, path: nil, query: nil, fragment: nil })\n", written("URI::HTTP.build({ host: name })\n")
    assert_equal "::URI::HTTPS.build(host: name,\n  path: \"/\", userinfo: nil, port: nil, query: nil, fragment: nil)\n", written("::URI::HTTPS.build(host: name,\n  path: \"/\")\n")
    assert_equal "URI::HTTP.build(userinfo: nil, host: name, port: nil, path: nil, query: nil, fragment: nil,)\n", written("URI::HTTP.build(scheme: \"http\", host: name,)\n")
    ["URI::HTTP.build({})\n", "URI::HTTP.build({ host: a, host: b })\n", "URI::HTTP.build({ scheme: name, host: name })\n", "URI::HTTP.build({ hots: name })\n", "URI::HTTP.build({ **rest })\n", "URI::HTTP.build([name])\n", "URI::MailTo.build({ host: name })\n", "Other.build({ host: name })\n"].each { |text| assert_nil written(text), text }
  end

  def test_the_least_that_a_pattern_matches
    least = ->(text) do
      program = Prism.parse(text).value
      Sigfactory::FilledTexts.matched(program.statements.body.last, program)
    end
    ["a.gsub(/[a-z]+/) { }", "a.sub(/x/) { }", "a.scan(/\\w+/)", "WORD = /\\w+/\na.gsub(WORD) { }"].each { assert_equal 1, least.(_1), _1 }
    ["a.gsub(/[a-z]*/) { }", "a.gsub(/a|/) { }", "a.gsub(word) { }", "a.gsub(\"\") { }", "a&.gsub(/a/) { }", "a.sub(/a=\\K.*/) { }", "a.scan(/(a)/)", "a.scan(WORD)", "a.scan"].each { assert_nil least.(_1), _1 }
  end

  def test_http_keeps_the_expression_for_the_scheme
    %w[HTTP HTTPS].each do |kind|
      read = "URI::#{kind}.build({ scheme: request.scheme, host: request.host })"
      call = Sigfactory::Parameters::Call.new(**Sigfactory::Parameters::Call.members.to_h { [_1, nil] }, line: 1, name: "build", reached: [], receiver_type: "singleton(::URI::#{kind})")
      assert_nil written(read)
      shadow = call.with(receiver_type: "singleton(::Local::URI::#{kind})")
      assert_nil Sigfactory::LiteralShapes.new(read, [shadow]).written
      assert_nil Sigfactory::LiteralShapes.new(read, [call, shadow]).written
      split = read.sub(".build", "\n  .build") + " || ::URI::#{kind}.build({})"
      changed = Sigfactory::LiteralShapes.new(split, [shadow, call.with(line: 2)]).written
      assert_includes changed || split, "scheme: request.scheme"
      ["::URI::HTTP.build(host: request.host)", "::URI::HTTPS.build(scheme: request.scheme, host: request.host)", '::URI::HTTP.build("shop.example")'].each do |other|
        mixed = "[" + read.sub(".build", ".\n  build") + ", " + other + "]"
        result = Sigfactory::LiteralShapes.new(mixed, [shadow, call.with(line: 2)]).written
        assert_includes (result || mixed).split(", ::URI").first, "scheme: request.scheme"
      end
      check = ->(text) { Sigfactory::LiteralShapes.new(text, [call]).written }
      result = check.call(read)
      assert_includes result, "request.scheme; nil)"
      assert_includes result, "host: request.host"
      assert_nil check.call(read.sub("request.scheme", "request.schemme"))
      assert_nil check.call(read.sub("request.host", "request.hots"))
      assert_nil check.call(read.sub("request.host", '"bad host"'))
      assert_nil check.call(read.sub("request.host", "other.host"))
      assert_nil check.call(read.sub("request.host", "request.host, port: :bad"))
      assert_nil check.call(read.sub("request.scheme", "request.scheme(:wrong)"))
    end
  end

  def test_a_local_builder_requires_its_own_keys
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      path = "app/controllers/origins_controller.rb"
      File.write(File.join(dir, path), <<~'RUBY')
        class OriginsController < ActionController::Base
          class URI
            class HTTP
              def self.build(parts) = parts.fetch(:path)
            end
          end
          def a = URI::HTTP.build(scheme: request.scheme, host: request.host)
          def b = URI::HTTP.build(host: request.host, scheme: request.scheme)
        end
      RUBY
      FileUtils.mkdir_p(File.join(dir, "sig"))
      File.write(File.join(dir, "sig/origins.rbs"), <<~'RBS')
        class OriginsController < ActionController::Base
          class URI
            class HTTP
              def self.build: ({host: String, path: String?}) -> String?
                            | ({userinfo: nil, host: String, port: nil, path: String?, query: nil, fragment: nil}) -> String?
            end
          end
        end
      RBS
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", path)
      assert_equal [7, 8], out.lines.filter_map { _1[/origins_controller\.rb:(\d+):/, 1]&.to_i }.uniq, out + err

      file = File.join(dir, path)
      dynamic = File.read(file).sub("def self.build(parts) = parts.fetch(:path)", "def self.method_missing(name, *args) = name == :build ? args.fetch(0).fetch(:path) : super")
      File.write(file, dynamic)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", path)
      assert_equal [7, 8], out.lines.filter_map { _1[/origins_controller\.rb:(\d+):/, 1]&.to_i }.uniq, out + err
    end
  end

  def test_request_parts_still_check_their_calls
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      path = "app/controllers/urls_controller.rb"
      File.write(File.join(dir, path), <<~'RUBY')
        class UrlsController < ActionController::Base
          def a = URI::HTTP.build({scheme: "http", host: request.host})
          def b = URI::HTTP.build({scheme: request.scheme, host: request.host})
          def c = URI::HTTP.build({scheme: request.schemme, host: request.host})
          def d = URI::HTTP.build({scheme: request.scheme, host: "bad host"})
          def e = URI::HTTPS.build(host: request.host, scheme: request.scheme)
          def f = URI::HTTP.build({scheme: request.scheme, host: request.hots})
          def g = URI::HTTP.build({scheme: response.request.scheme, host: response.request.host})
          def h = URI::HTTP.build({scheme: request.scheme, host: request.host, port: :no})
          def i = URI::HTTP.build({scheme: request.scheme, host: request.host}).nosuch
          def j = URI::HTTP.build({scheme: request.scheme, host: request.host, port: 80})
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", path)
      assert_equal [4, 5, 7, 9, 10, 11], out.lines.filter_map { _1[/urls_controller\.rb:(\d+):/, 1]&.to_i }.uniq, out + err
      assert_includes out, "schemme"
      assert_includes out, "hots"
    end
  end

  def test_the_check_reads_them
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/services/forms.rb"), <<~'RUBY')
        require "English"
        class Forms
          WORD = /[a-z]+/
          def a = "ab c".gsub(WORD) { |word| word[0].upcase + word[1..] }
          def b = "ab c".gsub(/[a-z]*/) { |word| word[0].upcase } # KEEP
          def c = "ab c".gsub(WORD) { |word| word[1].upcase } # KEEP
          def d = "ab c".gsub(WORD) { |word| word[0].upcse } # KEEP
          def e = "ab c".scan(/\w+/).map { |word| word[0].upcase }
          def f = "ab c".scan(/\w*/).map { |word| word[0].upcase } # KEEP
          def g = URI::HTTP.build({ scheme: "http", host: "shop.example" }).to_s
          def h = URI::HTTPS.build(host: "shop.example", port: 80).to_s
          def i = URI::HTTPS.build({ hots: "shop.example" }).to_s # KEEP
          def j = URI::HTTPS.build({ host: Order.lable }).to_s # KEEP
          def j2 = URI::HTTPS.build(host: "shop.example", path: "/", query: { a: 1 }).to_s # KEEP
          def j3 = URI::HTTPS.build(host: :shop).to_s # KEEP
          def k(term) = Order.where(["note LIKE :q", { q: term }]).to_a
          def l(term) = Order.find_by(["note LIKE ?", term])
          def m(term) = Order.where([1, term]) # KEEP
          def n = Order.where(["note = ?", Order.lable]) # KEEP
          def o
            system("true")
            $CHILD_STATUS.success?
          end
          def p = $CHILD_STATUS.success? # KEEP
          def q
            system("true")
            $CHILD_STATUS.sucess? # KEEP
          end
          def r = $PID + 1
          def s = $CHILD_STATS # KEEP
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/forms.rb")
      kept = File.readlines(File.join(dir, "app/services/forms.rb")).each_with_index.filter_map { |line, at| at + 1 if line.include?("# KEEP") }
      assert_equal kept, out.lines.filter_map { _1[/forms\.rb:(\d+):/, 1]&.to_i }.uniq, out + err
    end
  end
end

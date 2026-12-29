# frozen_string_literal: true

require "test_helper"

# What Ruby's library does and its signatures leave out.
class LibraryGapsTest < Minitest::Test
  # The place of the diagnostic is written as «name».
  def known?(text, message = "Type `(::String | nil)` does not have method `size`", defines: false)
    at = text.index("«")
    plain = text.delete("«»")
    row = Sigfactory::Diagnostic.new(path: "a.rb", line: text[0...at].count("\n") + 1, column: at - (text[0...at].rindex("\n") || -1) - 1, severity: "error", id: "Ruby::NoMethod",
                                     message:, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::LibraryGaps.new(->(name, _owner) { defines == true || defines == name }) { plain }.known?(row)
  end

  RUN = "Cannot find compatible overloading of method `capture2e` of type `singleton(::Open3)`"

  def test_a_spawn_directory_must_be_a_path
    call = ->(dir) { %Q[«Open3».capture2e({"A" => "1"}, "ruby", "-v", chdir: #{dir})] }
    ['"."', 'Pathname.new(".")', "dir"].each { |dir| assert known?(call.call(dir), RUN), dir }
    %w[nil true false :tmp 1 1.5 {} [] /tmp/].each { |dir| refute known?(call.call(dir), RUN), dir }
  end

  def test_spawn_reads_only_the_last_directory_and_allows_path_conversions
    call = ->(dir) { %Q[«Open3».capture2e({"A" => "1"}, "ruby", "-v", chdir: #{dir})] }
    assert known?(call.call('nil, chdir: "."'), RUN)
    refute known?(call.call('".", chdir: nil'), RUN)
    %w[capture2e popen2e popen_run spawn to_path to_str method_missing].each do |name|
      assert known?(call.call(':work'), RUN, defines: name), name
    end
    refute known?(call.call(':work'), RUN, defines: "capture3")
    refute known?(call.call(':work'), RUN)
  end

  def test_path_conversions_on_another_literal_or_a_model_do_not_hide_bad_directories
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "app/models"))
      File.write(File.join(dir, "app/models/item.rb"), <<~RUBY)
        class Item < ApplicationRecord
          delegate_missing_to :details
        end
        class Symbol
          def to_path = "."
        end
      RUBY
      model = Struct.new(:name, :superclass).new("Item", "ApplicationRecord")
      facts = Struct.new(:models) do
        def model(name) = models.find { _1.name == name }
      end.new([model])
      writes = Sigfactory::CLI.new(root: dir).send(:writers, facts)
      assert writes.call("to_path", "Symbol")
      refute writes.call("capture2e", "Open3")
      refute writes.call("to_path", "NilClass")
      refute writes.call("method_missing", "Integer")
      assert writes.call("method_missing", nil)
    end
  end

  def test_a_computed_conversion_name_can_still_supply_a_path
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "lib"))
      File.write(File.join(dir, "lib/path_job.rb"), 'class Symbol; define_method("to_" + "path") { "." }; end')
      facts = Struct.new(:models).new([])
      writes = Sigfactory::CLI.new(root: dir).send(:writers, facts)
      assert writes.call("to_path", "Symbol")
      refute writes.call("capture2e", "Open3")
      refute writes.call("to_path", "Integer")
    end
  end

  def test_the_environment_of_a_process
    ["out, status = «Open3».capture2e({ \"A\" => \"1\", \"B\" => nil }, \"git\", *rest, chdir: dir)\n",
     "env = { \"A\" => \"\#{1}\" }\n«Open3».capture2e(env, \"git\")\n"].each { assert known?(_1, RUN), _1 }
    ["«Open3».capture2e(\"git\", 1)\n", "«Open3».capture2e({ \"A\" => 1 }, \"git\")\n", "«Open3».capture2e({ a: \"1\" }, \"git\")\n", "«Open3».capture2e({ \"A\" => \"1\" })\n",
     "«Open3».capture2e({ \"A\" => \"1\" }, 1)\n", "«Open3».capture2e({ \"A\" => \"1\" }, \"git\", chdri: dir)\n",
     "env = { \"A\" => \"1\" }\nenv = 1\n«Open3».capture2e(env, \"git\")\n", "def a(env) = «Open3».capture2e(env, \"git\")\n"].each { refute known?(_1, RUN), _1 }
  end

  def test_a_socket_is_made_of_a_host_and_a_port
    more = "Unexpected positional argument"
    ["TCPServer.new(\"127.0.0.1\", «80»)\n", "::TCPServer.new(host, «port»)\n", "TCPServer.new(host, «0») { |server| server }\n"].each { assert known?(_1, more), _1 }
    ["TCPServer.new(\"127.0.0.1\", 80, «1»)\n", "TCPServer.new([], «80»)\n", "Server.new(host, «port»)\n", "TCPServer.nwe(host, «port»)\n", "TCPServer.new(host, port.to_s(1, «2»))\n", "TCPSocket.new(*list, «1»)\n"].each { refute known?(_1, more), _1 }
    assert known?("TCPServer.new(«80»)\n", "Cannot pass a value of type `::Integer` as an argument of type `(::String | nil)`")
    assert known?("TCPSocket.open(«\"a\"», 1)\n", "Cannot pass a value of type `::String` as an argument of type `::int`")
    assert known?("«Socket».tcp_server_sockets(\"a\", 1)\n", "Cannot find compatible overloading of method `tcp_server_sockets` of type `singleton(::Socket)`")
    refute known?("File.open(«\"a\"», 1)\n", "Cannot pass a value of type `::String` as an argument of type `::int`")
  end

  def test_a_required_parameter_behind_one_that_is_not
    one = "The method parameter is incompatible with the declaration `(*untyped) ?{ -> untyped } -> untyped`"
    whole = "Method parameters are incompatible with declaration `(*untyped, ?k: untyped) ?{ -> untyped } -> untyped`"
    assert known?("def label(size = 1, «name») = name\n", one)
    assert known?("def self.label(size = 1,\n  «name»)\n  name\nend\n", one)
    assert known?("def «label»(size = 1, *rest, name, k: 1) = name\n", whole)
    refute known?("def label(size = 1, «name» = 2) = name\n", one)
    refute known?("def label(size = 1, «name») = name\n", "The method parameter is incompatible with the declaration `(::Integer) -> untyped`")
  end

  def test_the_distance_of_two_numbers
    whole = "Cannot pass a value of type `::Integer` as an argument of type `::Float`"
    assert known?("assert_in_delta 60, seconds, «2»\n", whole)
    assert known?("assert_not_in_delta(60, seconds, «2», \"far\")\n", whole)
    refute known?("assert_in_delta 60, seconds, «\"2\"»\n", "Cannot pass a value of type `::String` as an argument of type `::Float`")
    refute known?("assert_near 60, seconds, «2»\n", whole)
    refute known?("other.assert_in_delta 60, seconds, «2»\n", whole)
    refute known?("assert_in_delta 60, seconds, wait(1, 2, «2»)\n", whole)
    refute known?("assert_in_delta 60, seconds, «2»\n", whole, defines: true)
  end

  def test_an_element_of_a_list_that_shows_one
    ["%w[a b].sample.«size»\n", "[:a, \"b\#{1}\"].first.«size»\n", "[1, 2.5].max.«size»\n", "COLORS = %w[a b].freeze\ndef a = COLORS.sample.«size»\n"].each { assert known?(_1), _1 }
    assert known?("%i[a b].last.«size»\n", "Type `(:a | :b | nil)` does not have method `size`")
    ["[].first.«size»\n", "[*list].first.«size»\n", "[a].first.«size»\n", "[nil].first.«size»\n", "%w[a b].first(0).«size»\n", "%w[a b].min { 1 }.«size»\n", "%w[a b].find.«size»\n",
     "COLORS = %w[a b]\nCOLORS.sample.«size»\n", "COLORS = [].freeze\nCOLORS.sample.«size»\n", "class A\n  COLORS = %w[a].freeze\nend\nclass B\n  COLORS = [].freeze\n  COLORS.sample.«size»\nend\n",
     "Other::COLORS.sample.«size»\n", "COLORS.sample.«size»\n"].each { refute known?(_1), _1 }
    refute known?("%w[a b].sample.«size»\n", defines: true)
    refute known?("%w[a b].sample.«size»\n", "Type `::String` does not have method `size`")
  end

  def test_the_key_that_a_hash_hands_its_block
    text = "Hash.new { |names, id| names[id] = id.«upcase» }\n"
    assert known?(text, "Type `::Hash::_Key` does not have method `upcase`")
    assert known?(text, "Cannot pass a value of type `::Hash::_Key` as an argument of type `::String`")
    refute known?(text, "Type `::Hash[::Hash::_Key, ::String]` does not have method `upcase`")
  end

  def test_the_numbers_of_a_range_with_no_end
    number = "Type `(::Integer | nil)` does not have method `*`"
    ["(1..).each { |n| n.«*»(2) }\n", "(1..).lazy.map { |n| n «*» 2 }.first(3)\n", "(0..).step(5) { |n| n «*» 2 }\n", "(0...).step(5).find { |n| list.any? { n «*» 2 } }\n",
     "(1..).each_with_index { |n, i| n «*» i }\n"].each { assert known?(_1, number), _1 }
    ["(nil..).each { |n| n «*» 2 }\n", "(a..).each { |n| n «*» 2 }\n", "(1..).each { |n| n = b\n n «*» 2 }\n", "(1..).lazy.map { b }.each { |n| n «*» 2 }\n", "n = 1\n(1..).each { |m| n «*» 2 }\n",
     "(1..).each_slice(2) { |n| n «*» 2 }\n", "(1..).each { |m| list.each { |n| n «*» 2 } }\n", "(1..).each_with_index { |m, n| n «*» 2 }\n"].each { refute known?(_1, number), _1 }
    refute known?("(1..).each { |n| n «*» 2 }\n", number, defines: true)
  end

  def test_the_path_of_the_caller
    maybe = "Type `(::String | nil)` does not have method `size`"
    ["caller_locations(1, 1).first.path.«size»\n", "caller_locations.first.path.«size»\n"].each { assert known?(_1, maybe), _1 }
    ["caller_locations(1, 1).first.label.«size»\n", "caller_locations(1, 1).first.absolute_path.«size»\n", "error.backtrace_locations.first.path.«size»\n", "tool.caller_locations.first.path.«size»\n"].each { refute known?(_1, maybe), _1 }
    refute known?("caller_locations(1, 1).first.path.«size»\n", maybe, defines: true)
  end

  def test_the_parts_of_a_uri_with_a_host
    ["uri = URI.parse(url)\nuri.host.present? && uri.path.«size» > 1\n",
     "uri = URI.parse(url)\nif uri.host && go\n  uri.path.«size»\nend\n",
     "uri = URI.parse(url)\nif uri.is_a?(URI::HTTP) && uri.host.present?\n  uri.scheme = uri.scheme.downcase\n  uri.path = uri.path.«chomp»\nend\n",
     "uri = URI.parse(url)\nuri.scheme.«size» if uri.scheme == \"https\"\n",
     "@uri ||= URI.parse(url).tap do |uri|\n  raise unless uri.host.present? && uri.path.«split»(\"/\").none? { |part| part == \"..\" }\nend\n"].each { assert known?(_1), _1 }
    ["uri = URI.parse(url)\nuri.path.«size»\n", "uri = URI.parse(url)\nuri.host.present? || uri.path.«size»\n", "uri = URI.parse(url)\nuri.host.present? && uri.query.«size»\n",
     "uri = URI.parse(url)\nuri.is_a?(URI::HTTP) && uri.path.«size»\n", "uri = URI.parse(url)\nuri.host.present? && uri.scheme.«size»\n",
     "uri = URI.parse(url)\nif uri.host.blank?\n  uri.path.«size»\nend\n", "uri = URI.parse(url)\nif uri.host.present?\n  1\nelse\n  uri.path.«size»\nend\n",
     "uri = page\nuri.host.present? && uri.path.«size»\n", "uri = URI.parse(url)\nuri = page\nuri.host.present? && uri.path.«size»\n",
     "uri = URI.parse(url)\nuri.path = nil\nuri.host.present? && uri.path.«size»\n", "uri = URI.parse(url)\nbase = URI.parse(url)\nbase.host.present? && uri.path.«size»\n",
     "def a(uri) = uri.host.present? && uri.path.«size»\n", "URI.parse(url).tap { |uri| list.each { |uri| uri.host.present? && uri.path.«size» } }\n"].each { refute known?(_1), _1 }
  end
end

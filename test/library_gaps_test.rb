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
    Sigfactory::LibraryGaps.new(->(_name, _owner) { defines }) { plain }.known?(row)
  end

  RUN = "Cannot find compatible overloading of method `capture2e` of type `singleton(::Open3)`"

  def test_a_spawn_directory_can_change_before_it_reaches_spawn
    # A conversion, a wrapper or a copy of the options can turn :work
    # into a path. Run each in isolation so the patches cannot escape.
    %w[spawn_directory/app/services computed_directory/lib wrapped_directory/lib copied_directory/lib].each do |folder|
      file = File.join(__dir__, "probes/command-line-options", folder, "path_job.rb")
      text = File.readlines(file).find { _1.include?("def custom") }
      assert known?(text.sub("Open3", "«Open3»"), RUN), folder
      assert system(RbConfig.ruby, "-W0", "-r#{file}", "-e", "exit PathJob.new.custom.last.success?"), folder
    end
    assert known?('«Open3».capture2e({ "A" => "1" }, "ruby", "-v", chdir: nil, chdir: ".")', RUN)
  end

  def test_the_environment_of_a_process
    ["out, status = «Open3».capture2e({ \"A\" => \"1\", \"B\" => nil }, \"git\", *rest, chdir: dir)\n",
     "env = { \"A\" => \"\#{1}\" }\n«Open3».capture2e(env, \"git\")\n"].each { assert known?(_1, RUN), _1 }
    ["«Open3».capture2e(\"git\", 1)\n", "«Open3».capture2e({ \"A\" => 1 }, \"git\")\n", "«Open3».capture2e({ a: \"1\" }, \"git\")\n", "«Open3».capture2e({ \"A\" => \"1\" })\n",
     "«Open3».capture2e({ \"A\" => \"1\" }, 1)\n", "«Open3».capture2e({ \"A\" => \"1\" }, \"git\", chdri: dir)\n",
     "env = { \"A\" => \"1\" }\nenv = 1\n«Open3».capture2e(env, \"git\")\n", "def a(env) = «Open3».capture2e(env, \"git\")\n"].each { refute known?(_1, RUN), _1 }
  end

  # Ruby is the measure: a form that is known opens the file, and one that
  # raises keeps its refusal.
  def test_a_csv_file_is_opened
    require "csv"
    whole = "Type `singleton(::CSV)` does not have method `open`"
    Dir.mktmpdir do |dir|
      path = File.join(dir, "a.csv")
      File.write(path, "a\tb\n")
      good = ["CSV.«open»(path, \"r\", col_sep: \"\\t\") { |csv| csv.shift }", "CSV.«open»(path)", "::CSV.«open»(path, \"rb\", **{ col_sep: \"\\t\", \"headers\": true })", "CSV.«open»(path, mode, encoding: \"UTF-8\", write_headers: true).shift"]
      good += Sigfactory::LibraryGaps::CSV_OPTIONS.map { "CSV.«open»(path, \"r\", #{_1}: nil)" }
      bad = ["CSV.«open»", "CSV.«open»(nil)", "CSV.«open»(path, \"r\", col_spe: 1)", "CSV.«open»(path, \"r\", **{ col_spe: 1 })", "CSV.«open»(path, \"r\", 0o644, 1)", "CSV.«open»(col_sep: \",\")"]
      mode = "r"
      bad.each do |text|
        refute known?(text, whole), text
        assert_raises(ArgumentError, TypeError, text) { binding.eval(text.delete("«»"), __FILE__, __LINE__) }
      end
      good.each do |text|
        assert known?(text, whole), text
        binding.eval(text.delete("«»"), __FILE__, __LINE__)
      rescue ArgumentError, TypeError, NoMethodError => error
        refute_match(/unknown keyword|wrong number|undefined method/, error.message, text) unless text.include?(": nil)") && !error.message.include?("unknown keyword")
      end
      assert_equal "r", mode
    end
    ["CSV.«open»(*paths)", "CSV.«open»(path, \"r\", **options)", "CSV.«open»(path, \"r\", key => 1)", "CSV.«opne»(path)"].each { refute known?(_1, whole), _1 }
    refute known?("CSV.«open»(path)", whole, defines: true), "the app has an open of its own"
    refute known?("File.«open»(path)", "Type `singleton(::Files)` does not have method `open`")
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

# frozen_string_literal: true

require "test_helper"

# The parts of a URI whose text starts as an address on the web.
class WebAddressesTest < Minitest::Test
  # The read is written as «uri.host».
  def given?(text)
    at = text.index("«") or raise "no place"
    line, column = text[0...at].count("\n") + 1, at - (text[0...at].rindex("\n") || -1) - 1
    Sigfactory::WebAddresses.edits(Prism.parse(text.delete("«»")).value).any? { |row, from,| [row, from] == [line, column] }
  end

  def test_an_address_on_the_web_has_its_parts
    ["uri = URI(\"https://a.example/\#{id}\")\nputs «uri.host»\n", "uri = URI.parse(\"http://a.example\")\nputs «uri.path»\n", "uri = ::URI.parse(\"HTTPS://\#{host}/v1\")\nputs «uri.request_uri»\n",
     "HOST = \"https://a.example\".freeze\nuri = URI(\"\#{HOST}/v1\")\nputs «uri.scheme»\n", "class A\n  HOST = \"https://a.example\"\n  def a\n    uri = URI(HOST)\n    puts «uri.hostname»\n  end\nend\n",
     "uri = URI::HTTPS.build(host: \"a.example\", path: path)\nputs «uri.host»\n", "BASE = URI(\"https://a.example\").freeze\nputs «BASE.host»\n", "puts «URI(\"https://a.example\").host»\n",
     "uri = URI(\"https://a.example\")\nuri.query = \"a=1\"\nget = Net::HTTP::Get.new(uri)\nputs \"\#{uri}\"\nNet::HTTP.start(«uri.host», uri.port) { |http| http.request(get) }\n",
     "uri = URI(\"https://a.example\")\nputs «uri.host»\nuri.host = nil\n"].each { assert given?(_1), _1 }
  end

  def test_where_a_part_may_be_missing_the_finding_stays
    ["uri = URI(url)\nputs «uri.host»\n", "uri = URI(\"mailto:\#{to}\")\nputs «uri.host»\n", "uri = URI(\"\#{base}/v1\")\nputs «uri.host»\n", "uri = URI(\"//a.example\")\nputs «uri.scheme»\n", "uri = URI(\"https:\#{rest}\")\nputs «uri.host»\n",
     "uri = URI(\"https://a.example\")\nuri.host = nil\nputs «uri.host»\n", "uri = URI(\"https://a.example\")\nstrip(uri)\nputs «uri.host»\n", "uri = URI(\"https://a.example\")\nuri.send(:host=, nil)\nputs «uri.host»\n",
     "uri = URI(\"https://a.example\")\nuri = URI(other) if other\nputs «uri.host»\n", "uri = URI(\"https://a.example\")\nsame = uri\nsame.host = nil\nputs «uri.host»\n", "def a(uri) = puts(«uri.host»)\n",
     "uri = URI(\"https://a.example\")\nlist.each do\n  puts «uri.host»\n  uri.host = nil\nend\n", "uri = Shop::URI(\"https://a.example\")\nputs «uri.host»\n", "uri = Shop::URI.parse(\"https://a.example\")\nputs «uri.host»\n",
     "class A\n  HOST = \"https://a.example\"\nend\nclass B\n  def a = «URI(HOST).host»\nend\n", "HOST = \"https://a.example\"\nHOST = \"mailto:a\"\nputs «URI(HOST).host»\n", "uri = URI::HTTPS.build(host: host)\nputs «uri.host»\n",
     "uri = URI(\"https://a.example\")\nputs «uri.query»\n"].each { refute given?(_1), _1 }
  end

  def test_ruby_gives_each_part_or_raises
    ends = ["", "/", "?", "#", "@", ":", "//", "[", "a b", "%", "\n", "a@/", ":80", "é", "[::1]", "/?#"]
    ends.product(["https://%s", "http://%s/v1", "https://a.example%s", "https://%s.example"]).each do |rest, form|
      uri = URI(format(form, rest))
      %i[host hostname path scheme request_uri].each { |part| assert_kind_of String, uri.public_send(part), uri.inspect }
    rescue URI::Error
      next
    end
  end

  def test_check_keeps_a_misspelled_call_and_a_missing_part
    good = ["uri = URI(\"https://a.example/\#{id}\")\n  Net::HTTP.start(uri.host, uri.port) { |http| http.get(uri.request_uri) }", "uri = URI.parse(\"https://a.example\")\n  http = Net::HTTP.new(uri.host, uri.port)\n  http.get(uri.path)"]
    bad = ["uri = URI(\"https://a.example\")\n  uri.host.upcsae", "uri = URI(\"https://a.example\")\n  uri.request_uri.upcsae", "uri = URI(\"https://a.example\")\n  Integer.sqrt(uri.path)", "uri = URI(id)\n  uri.host.upcase", "uri = URI(\"https://a.example\")\n  uri.hots"]
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      defs = [*good, *bad].each_with_index.map { |body, at| "def m#{at}(id)\n  #{body}\nend\n" }
      starts = defs.each_with_object([4]) { |text, lines| lines << (lines.last + text.lines.size) }
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "require \"net/http\"\nrequire \"uri\"\nclass Labels\n#{defs.join}end\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      _, out, err = Shop.sigfactory(root, "check", "--no-baseline")
      assert_equal [2, 3, 4, 5, 6], out.lines.grep(%r{\Alib/labels\.rb.*\[error\]}).map { |row| starts.rindex { _1 <= row[/:(\d+):/, 1].to_i } }.uniq, out + err
    end
  end
end

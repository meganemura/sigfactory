# frozen_string_literal: true

require "test_helper"

class KeywordDefaultFlowTest < Minitest::Test
  def test_an_omitted_keyword_reaches_storage_and_the_reader_only_with_the_switch
    before = ENV["SIGFACTORY_KEYWORD_DEFAULT"]
    Dir.mktmpdir do |root|
      Probe.write(root, "notice.gemspec", 'Gem::Specification.new { |s| s.name = "notice" }')
      Probe.write(root, "lib/notice.rb", <<~SOURCE)
        class Notice
          attr_reader :text

          def self.empty = new
          def self.labelled = new(text: "hello")

          def initialize(text: nil)
            @text = text
          end
        end
      SOURCE
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      %w[0 1 0].each do |flag|
        ENV["SIGFACTORY_KEYWORD_DEFAULT"] = flag
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, out + err
        written = File.read(File.join(root, "sig/sigfactory/notice.rbs"))
        RBS::Parser.parse_signature(written)
        if flag == "1"
          assert_match(/def initialize: .*\?text: .*::String.*nil/, written)
          assert_match(/@text: ::String \| nil/, written)
          assert_match(/def text: .*-> .*::String \| nil/, written)
          status, out, err = Shop.sigfactory(root, "check", "--no-baseline", "--frozen")
          assert_equal 0, status, out + err
        else
          assert_includes written, "?text: untyped"
          refute_includes written, "@text: ::String"
          assert_match(/def text: .*-> untyped$/, written)
        end
      end
    end
  ensure
    ENV["SIGFACTORY_KEYWORD_DEFAULT"] = before
  end
end

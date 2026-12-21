# frozen_string_literal: true

require "test_helper"

class TerminalCallTest < Minitest::Test
  def test_keyword_evidence
    project = Sigfactory::ScarpProject.allocate
    source = 'render action: "index"'
    node = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("example.rb", 1, source: source))
    call = {
      "method_name" => "render", "kind" => "typed", "return_type" => "::String",
      "method_decls" => ["::Page#render"], "arguments" => [], "keyword_splats" => [],
      "keywords" => { "action" => "::String" },
      "start" => { "line" => 1, "column" => 0 }, "end" => { "line" => 1, "column" => source.size }
    }
    accepts = ->(*rows) { project.send(:terminal_call?, { "calls" => rows }, node, "::String") }
    assert accepts.call(call)
    refute accepts.call
    refute accepts.call(call, call)
    refute accepts.call(call.merge("keywords" => { "action" => "untyped" }))
    refute accepts.call(call.merge("keywords" => {}))
    refute accepts.call(call.merge("method_decls" => []))
    refute accepts.call(call.merge("return_type" => "::Integer"))
    refute accepts.call(call.merge("keyword_splats" => ["untyped"]))
  end

  def test_nested_send_requires_the_inner_record
    project = Sigfactory::ScarpProject.allocate
    source = "deliver route"
    node = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("example.rb", 1, source: source))
    outer = {
      "method_name" => "deliver", "kind" => "typed", "return_type" => "::Integer",
      "method_decls" => ["::Page#deliver"], "arguments" => [{ "node" => "send", "type" => "::String" }],
      "keyword_splats" => [], "keywords" => {},
      "start" => { "line" => 1, "column" => 0 }, "end" => { "line" => 1, "column" => source.size }
    }
    inner = outer.merge("method_name" => "route", "return_type" => "::String", "arguments" => [],
                        "start" => { "line" => 1, "column" => 8 }, "method_decls" => ["::Page#route"])
    accepts = ->(*rows) { project.send(:terminal_call?, { "calls" => [outer, *rows] }, node, "::Integer") }
    assert accepts.call(inner)
    refute accepts.call
    refute accepts.call(inner, inner)
    refute accepts.call(inner.merge("return_type" => "::Symbol"))
    refute accepts.call(inner.merge("kind" => "no_method"))
    refute accepts.call(inner.merge("arguments" => [{ "type" => "untyped" }]))
  end

  def test_discarded_choice
    checker = ENV["SIGFACTORY_CHECKER"]
    old = ENV["SIGFACTORY_TERMINAL_CALL"]
    skip unless Sigfactory::ScarpProject.available?
    ENV["SIGFACTORY_CHECKER"] = "scarp"
    Dir.mktmpdir do |root|
      Probe.write(root, "parcel.gemspec", 'Gem::Specification.new { |s| s.name = "parcel" }')
      Probe.write(root, "lib/parcel.rb", <<~SOURCE)
        class Parcel
          def independent(flag)
            Integer("1", exception: flag)
            Integer("2")
          end
          def helper = "2"
          def composed(flag)
            Integer("1", exception: flag)
            Integer(helper)
          end
          def dependent(flag)
            value = Integer("1", exception: flag)
            Integer(value)
          end
          def early(flag)
            return flag if flag
            Integer("1", exception: flag)
            Integer("2")
          end
        end
      SOURCE
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      %w[0 1 0].each do |flag|
        ENV["SIGFACTORY_TERMINAL_CALL"] = flag
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, out + err
        text = File.read(File.join(root, "sig/sigfactory/parcel.rbs"))
        expected = flag == "1" ? "::Integer" : "untyped"
        assert_match(/def independent: .* -> #{expected}$/, text)
        assert_match(/def composed: .* -> #{expected}$/, text)
        assert_match(/def dependent: .* -> untyped$/, text)
        assert_match(/def early: .* -> untyped$/, text)
        status, out, err = Shop.sigfactory(root, "check", "--no-baseline", "--frozen")
        assert_equal 0, status, out + err
      end
    end
  ensure
    ENV["SIGFACTORY_CHECKER"] = checker
    ENV["SIGFACTORY_TERMINAL_CALL"] = old
  end
end

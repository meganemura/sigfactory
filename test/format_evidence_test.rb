# frozen_string_literal: true

require "test_helper"

class FormatEvidenceTest < Minitest::Test
  def test_a_contextual_keyword_type_is_not_independent_evidence
    entry = {
      "method_name" => "render", "kind" => "typed", "return_type" => "::String",
      "method_decls" => ["::Page#render"], "arguments" => [], "keyword_splats" => [],
      "keywords" => { "json" => "::String" }
    }
    accepts = lambda do |source, record = entry|
      node = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("test", 1, source: source))
      Sigfactory::ScarpProject.format_evidence?(node, record)
    end
    literal = 'render json: "ok"'
    assert accepts.call(literal)
    refute accepts.call("render json: input")
    refute accepts.call("render json: @value")
    refute accepts.call("render json: convert(input)")
    refute accepts.call("render(**{json: input})")
    refute accepts.call(literal, entry.merge("keywords" => {}))
    refute accepts.call(literal, entry.merge("keywords" => { "json" => "untyped" }))
    refute accepts.call(literal, entry.merge("chosen_by_untyped" => true))
    refute accepts.call(literal, entry.merge("untyped_branch" => true))
    refute accepts.call(literal, entry.merge("kind" => "error"))
    refute accepts.call(literal, entry.merge("method_decls" => ["::Page#render", "::Base#render"]))
  end

  def test_one_method_name_cannot_certify_an_overload
    key = "SIGFACTORY_RESPOND_TO"
    old = ENV[key]
    skip unless Sigfactory::ScarpProject.available? && Sigfactory::ScarpProject.results_supported?

    ENV[key] = "1"
    Dir.mktmpdir do |root|
      Probe.write(root, "Steepfile", "target :probe do\n  check 'probe.rb'\n  signature 'probe.rbs'\nend\n")
      Probe.write(root, "probe.rbs", <<~RBS)
        module ActionController
          module MimeResponds
            def respond_to: () { (Collector) -> untyped } -> untyped
          end
        end
        class Collector
          def json: () { () -> untyped } -> untyped
        end
        class Page
          include ActionController::MimeResponds
          def render: (json: String) -> String
                    | (json: untyped) -> untyped
          def unknown: (untyped) -> untyped
          def known: () -> untyped
          def expanded: (untyped) -> untyped
        end
      RBS
      Probe.write(root, "probe.rb", <<~SOURCE)
        class Page
          def unknown(input)
            respond_to { |f| f.json { render json: input } }
          end
          def known
            respond_to { |f| f.json { render json: "ok" } }
          end
          def expanded(input)
            respond_to { |f| f.json { render(**{ json: input }) } }
          end
        end
      SOURCE
      project = Sigfactory::ScarpProject.new(root)
      types = project.results.to_h { |row| [row.name, row.body] }
      assert_equal "::String", types.fetch("known"), types
      assert_equal "untyped", types.fetch("unknown"), types
      assert_equal "untyped", types.fetch("expanded"), types

      file = project.send(:files_with_results).fetch("probe.rb")
      known = file.fetch("calls").find { _1["method_name"] == "render" && _1.dig("start", "line") == 6 }
      refute_nil known
      file.fetch("calls") << known.dup
      assert_equal "untyped", project.results.find { _1.name == "known" }.body
    end
  ensure
    ENV[key] = old
  end
end

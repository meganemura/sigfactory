# frozen_string_literal: true

require_relative "test_helper"

class TagExitsTest < Minitest::Test
  def test_an_untyped_argument_does_not_select_a_block_on_a_direct_element
    skip unless Sigfactory::ScarpProject.available?
    require "open3"
    Dir.mktmpdir do |root|
      File.write(File.join(root, "Steepfile"), "target :probe do\n  check 'probe.rb'\n  signature 'sig'\nend\n")
      File.write(File.join(root, "probe.rb"), <<~SOURCE)
        class Probe
          def direct(x) = tag.div(x)
          def explicit(x) = tag.div(x) { break 1 }
          def pass(x, &) = tag.div(x, &)
        end
      SOURCE
      path = File.join(root, Sigfactory::Workspace::SIGNATURES, Sigfactory::Signatures.path_of(Sigfactory::Workspace::TAG_BUILDER))
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, <<~RBS)
        module ActionView
          module Helpers
            module TagHelper
              class TagBuilder
                %a{hypothesis: H_view_tags} def div: (?untyped content, ?escape: untyped, **untyped options) -> ::String | (?untyped content, ?escape: untyped, **untyped options) ?{ (?) -> untyped } -> untyped
              end
            end
          end
        end
        class Probe
          def tag: () -> ::ActionView::Helpers::TagHelper::TagBuilder
          def direct: (untyped) -> untyped
          def explicit: (untyped) -> untyped
          def pass: (untyped) ?{ (?) -> untyped } -> untyped
        end
      RBS
      out, err, status = Open3.capture3(Scarp.command_env, Scarp.executable, "check", "--format=json", "--results", "--calls", chdir: root)
      assert status.success?, err + out
      file = JSON.parse(out).fetch("files").find { _1["path"] == "probe.rb" }
      project = Sigfactory::ScarpProject.new(root)
      tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("probe.rb", 1, source: File.read(File.join(root, "probe.rb"))))
      parents = project.send(:parents_of, tree)
      rows = Sigfactory::ScarpProject.results_from(file)
      assert_equal "untyped", rows.first.body
      recover = ->(unknown = Set.new) { project.send(:with_tag_exits, file, rows, tree, parents, unknown).map(&:body) }
      assert_equal ["::String", "untyped", "untyped"], recover.call
      assert_equal "untyped", recover.call(Set[[2, "direct", false]]).first
      call = file.fetch("calls").find { _1["method_name"] == "div" && _1.dig("start", "line") == 2 }
      call["method_decls"] << "::Other#div"
      assert_equal "untyped", recover.call.first
      call["method_decls"].pop
      File.write(path, File.read(path).sub("%a{hypothesis: H_view_tags}", ""))
      assert_equal "untyped", recover.call.first
    end
  end
end

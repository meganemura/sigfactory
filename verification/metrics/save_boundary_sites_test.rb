# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "tmpdir"

class SaveBoundarySitesTest < Minitest::Test
  def test_direct_links_are_local_and_ambiguous_links_are_not_selected
    Dir.mktmpdir do |root|
      Dir.mkdir(File.join(root, "app"))
      File.write(File.join(root, "app", "sample.rb"), <<~RUBY)
        class A
          after_save :record, if: :allowed?
          after_commit :both
          after_save :both
          def record = saved_change_to_name?
          def allowed? = will_save_change_to_name?
          def both = saved_change_to_name?
          def self.record = saved_change_to_name?
        end
        class Placement
          after_save :guarded
          def guarded
            return unless saved_change_to_a? || saved_change_to_b? || saved_change_to_c?
            saved_change_to_d?
          end
        end
        class B
          def record = saved_change_to_name?
        end
      RUBY
      out, status = Open3.capture2(RbConfig.ruby, File.join(__dir__, "save_boundary_sites.rb"), root)
      assert status.success?
      out = out.gsub(/ *=> */, "=>")
      assert_includes out, "[:after_save, :body]]=>5"
      assert_includes out, "[:after_save, :condition]]=>1"
      assert_includes out, ":ambiguous]=>1"
      assert_includes out, ":unknown]=>2"
      [[0, 2], [1, 1], [2, 0], :unknown].each { |index| assert_includes out, "[:plain, #{index.inspect}]=>#{index == :unknown ? 2 : 1}" }
    end
  end
end

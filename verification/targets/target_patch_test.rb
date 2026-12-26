# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "ledger"
require_relative "target_patch"

class TargetPatchTest < Minitest::Test
  SCRIPT = File.join(__dir__, "target_patch.rb")
  LOBSTERS = File.join(__dir__, "lobsters")

  PATCH = <<~DIFF
    diff --git a/lib/orders.rb b/lib/orders.rb
    --- a/lib/orders.rb
    +++ b/lib/orders.rb
    @@ -1,3 +1,3 @@
     def orders(file)
    -  YAML.load_stream(file)
    +  YAML.safe_load_stream(file)
     end
  DIFF

  def shop(patch: PATCH)
    Dir.mktmpdir do |dir|
      dir = File.realpath(dir)
      %w[shop copy].each do |folder|
        FileUtils.mkdir_p("#{dir}/#{folder}/lib")
        File.write("#{dir}/#{folder}/lib/orders.rb", "def orders(file)\n  YAML.load_stream(file)\nend\n")
      end
      File.write("#{dir}/shop.patch", patch) if patch
      yield dir
    end
  end

  def run_script(*args) = Open3.capture2e("ruby", SCRIPT, *args)

  def test_the_copy_gets_the_patch_and_the_checkout_stays
    shop do |dir|
      said, status = run_script("apply", "#{dir}/shop", "#{dir}/copy")
      assert status.success?, said
      assert_includes File.read("#{dir}/copy/lib/orders.rb"), "safe_load_stream"
      refute_includes File.read("#{dir}/shop/lib/orders.rb"), "safe_load_stream"
      assert_match(/\A\h{12}\z/, run_script("digest", "#{dir}/shop/").first)
    end
  end

  # git apply skips such a file and says nothing.
  def test_a_copy_inside_another_repository_gets_the_patch
    shop do |dir|
      system("git", "init", "-q", dir, exception: true)
      TargetPatch.apply("#{dir}/shop", "#{dir}/copy")
      assert_includes File.read("#{dir}/copy/lib/orders.rb"), "safe_load_stream"
    end
  end

  def test_a_patch_that_does_not_fit_stops_the_run
    shop do |dir|
      File.write("#{dir}/copy/lib/orders.rb", "def orders(file) = JSON.load(file)\n")
      said, status = run_script("apply", "#{dir}/shop", "#{dir}/copy")
      refute status.success?
      assert_includes said, "nothing is measured"
    end
  end

  def test_a_target_with_no_patch_is_measured_as_it_is
    shop(patch: nil) do |dir|
      assert_equal ["", true], run_script("digest", "#{dir}/shop").then { |said, status| [said, status.success?] }
      said, status = run_script("apply", "#{dir}/shop", "#{dir}/copy")
      assert status.success?, said
      refute_includes File.read("#{dir}/copy/lib/orders.rb"), "safe_load_stream"
    end
  end

  def test_a_graded_line_is_the_line_the_run_read
    shop do |dir|
      File.write("#{dir}/shop/lib/items.rb", "Item = 1\n")
      checkout = Ledger::Checkout.new("#{dir}/shop")
      assert_equal "  YAML.safe_load_stream(file)", checkout.lines("lib/orders.rb")[1]
      assert_equal ["Item = 1"], checkout.lines("lib/items.rb")
    end
  end

  # The numbers of Lobsters are read as those of the app with one line changed.
  def test_the_patch_of_lobsters_changes_one_line
    changed = File.readlines(TargetPatch.file(LOBSTERS)).grep(/\A[+-](?![+-])/)
    assert_equal %w[- +], changed.map { _1[0] }
    skip "Lobsters submodule unavailable" unless File.file?("#{LOBSTERS}/lib/tasks/migrate.rake")

    assert_includes TargetPatch.read(LOBSTERS, "lib/tasks/migrate.rake"), changed.last[1..]
  end
end

# frozen_string_literal: true

# Run with bundle exec ruby -Itest PATH from a checkout with Lean.
require "test_helper"
require "open3"
require "json"

class EvidenceRoots < Minitest::Test
  def test_distinct_roots
    Dir.mktmpdir do |dir|
      names = ENV["LEADING_SPACE"] == "1" ? ["second", " second"] : %w[first second]
      roots = names.map do |name|
        root = File.join(dir, name, "shop")
        FileUtils.mkdir_p(root)
        Shop.copy(root, database: true)
        root
      end
      File.write(File.join(roots.last, "app/models/extra_receipt.rb"), <<~SRC)
        class ExtraReceipt
          def summary = "receipt"
          def printed = false
        end
      SRC
      git = ["git", "-C", dir]
      system(*git, "init", "-q", exception: true)
      system(*git, "add", "-f", *names.map { File.join(_1, "shop", "app") }, exception: true)
      system(*git, "-c", "user.name=Replay", "-c", "user.email=replay@example.invalid", "commit", "-qm", "Both apps", exception: true)
      reports = roots.map.with_index do |root, i|
        code, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, code, out + err
        path = File.join(dir, "#{i}.json")
        _, errors, status = Open3.capture3(RbConfig.ruby, "-Ilib", "verification/metrics/verified_rbs.rb", "--methods", path, root)
        assert status.success?, errors
        doc = JSON.parse(File.read(path))
        assert doc.fetch("measured")
        p doc.slice("app_root", "app", "app_revision", "revision", "totals")
        [path, doc.fetch("totals").fetch("generated")]
      end
      refute_equal reports.first.last, reports.last.last
      values = reports.reverse.map do |path, _|
        code, out, err = Shop.sigfactory(roots.last, "stats", "--json", "--evidence", path)
        assert_equal 0, code, err
        row = JSON.parse(out).fetch("verified_coverage")
        p row
        row.fetch("percentage")
      end
      refute_nil values.first
      assert_nil values.last, "The sibling's report was accepted"
    end
  end
end

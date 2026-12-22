# frozen_string_literal: true

# From the checkout under test, bundle exec ruby -Itest /path/to/vendor.rb.
# Synthetic historical totals for consumer testing only.
require "test_helper"
require "open3"

class VendorStats < Minitest::Test
  def test_install_path
    Dir.mktmpdir do |root|
      app = File.join(root, "sample")
      FileUtils.mkdir_p(app)
      Shop.copy(app, database: true)
      git = ["git", "-C", app]
      system(*git, "init", "-q", exception: true)
      system(*git, "-c", "user.name=Replay", "-c", "user.email=replay@example.invalid", "commit", "--allow-empty", "-qm", "sample", exception: true)
      revision = Open3.capture2(*git, "rev-parse", "HEAD").first.strip
      report = File.join(root, "report.json")
      File.write(report, JSON.generate(format: 1, app: "sample", app_revision: revision, revision: "a"*40, measured: true,
                                       failure: nil, totals: {verified: 1, generated: 2}))
      paths = [File.join(root, "gems"), File.join(app, "vendor/bundle/ruby/3.4.0/gems")]
      results = paths.map do |path|
        gem_dir = File.join(path, "sigfactory-#{Sigfactory::VERSION}")
        FileUtils.mkdir_p(gem_dir)
        FileUtils.cp_r(%w[lib exe sig], gem_dir)
        cmd = [RbConfig.ruby, File.join(gem_dir, "exe/sigfactory"), "stats", "--json", "--evidence", report]
        out, err, status = Open3.capture3(*cmd, chdir: app)
        assert status.success?, err
        row = JSON.parse(out).fetch("verified_coverage")
        p [row["percentage"], row["reason"]]
        row.fetch("percentage")
      end
      assert_equal [50.0, 50.0], results
    end
  end
end

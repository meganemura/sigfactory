# frozen_string_literal: true

# Run via rails runner in a disposable PostgreSQL test checkout.
require "digest"
require "tmpdir"
require "json"

module SqlSelectionProbe
  Sub = Struct.new(:id, :repo_id, :email_limit)
  module_function

  def assigners
    Dir.mktmpdir do |tmp|
      dir = File.join(tmp, "app/models")
      FileUtils.mkdir_p(dir)
      %w[issue issue_assigner].each { |n| FileUtils.cp(Rails.root.join("app/models/#{n}.rb"), dir) }
      %w[skip_missing_repo batch_refill sql_selection].filter_map do |name|
        system("git", "apply", File.join(__dir__, "#{name}.patch"), chdir: tmp, exception: true)
        next if name == "skip_missing_repo"
        code = File.read(File.join(dir, "issue_assigner.rb"))
        scope = Module.new
        scope.module_eval(code, "issue_assigner.rb")
        [Digest::SHA256.hexdigest(code), scope::IssueAssigner.new(nil, [])]
      end
    end
  end

  def prepare(db)
    %w[issues issue_assignments].each do |table|
      db.execute("CREATE TEMP TABLE #{table} (LIKE public.#{table} INCLUDING INDEXES) ON COMMIT DROP")
    end
    db.execute(<<~SQL)
      INSERT INTO pg_temp.issues (id, repo_id, state, created_at, updated_at)
      SELECT id, repo_id, state, now(), now() FROM (VALUES
        (1,7,'open'), (2,7,'open'), (3,7,'open'), (4,8,'open'),
        (5,7,'closed'), (6,NULL,'open'), (7,7,NULL)) AS rows(id,repo_id,state)
    SQL
    raise "non-nullable issue_id" unless db.columns("issue_assignments").find { _1.name == "issue_id" }.null
  end

  def run(db)
    prepare(db)
    versions = assigners
    sets = (0..7).map { |mask| (1..3).select { |id| mask[id - 1] == 1 } }
    rows = []
    sets.product([false, true]).each do |blocked, poison|
      db.execute("DELETE FROM pg_temp.issue_assignments")
      pairs = [[9, nil], [9, 1], [nil, 2]] + blocked.map { [8, _1] }
      pairs << [8, nil] if poison
      pairs.each_with_index do |(sub, issue), index|
        db.execute(<<~SQL)
          INSERT INTO pg_temp.issue_assignments (id, repo_subscription_id, issue_id, created_at, updated_at)
          VALUES (#{index + 1}, #{db.quote(sub)}, #{db.quote(issue)}, now(), now())
        SQL
      end
      sets.product((0..4).to_a).each do |seen, limit|
        results = versions.map do |_, assigner|
          assigner.send(:issues_for_sub, Sub.new(8, 7, limit), seen).map(&:id)
        end
        rows << [blocked, poison, seen, limit, *results]
      end
    end
    { postgres: db.select_value("SHOW server_version_num"), rails: Rails.version,
      digests: versions.map(&:first), rows: rows }
  end
end

raise "test only" unless Rails.env.test?
ActiveRecord::Base.connection_pool.with_connection do |db|
  raise "requires PostgreSQL" unless db.adapter_name == "PostgreSQL"
  db.transaction do
    data = ActiveRecord::Base.uncached { SqlSelectionProbe.run(db) }
    File.open(ENV.fetch("SIGFACTORY_SQL"), "wx") { _1.puts JSON.generate(data) }
    raise ActiveRecord::Rollback
  end
end

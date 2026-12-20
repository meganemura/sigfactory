# frozen_string_literal: true

# Standalone replay. Load only the pinned assigner in an isolated namespace.
require_relative "check_skip_missing_repo"

module BatchReplay
  Sub = Struct.new(:id, :repo_id, :repo, :email_limit, :issue_assignments) do
    # Like a persisted ActiveRecord key, independent of association writes.
    def hash = id.hash
  end
  Row = Struct.new(:id, :verdict, :visits) do
    def valid_for_user?(*, **)
      visits << id
      verdict
    end
  end

  class Writes < Array
    def create(issue_id:, delivered: false)
      self << [issue_id, delivered]
    end
  end

  module_function

  def load_assigner(tmp, digest)
    file = File.join(tmp, "app/models/issue_assigner.rb")
    raise "wrong assigner" unless Digest::SHA256.file(file).hexdigest == digest
    scope = Module.new
    scope.const_set(:Issue, Class.new)
    scope::Issue.const_set(:OPEN, "open")
    scope.module_eval(File.read(file), file)
    scope
  end

  def run(scope, bits, limit)
    visits = []
    rows = bits.each_with_index.map { |v, i| Row.new(i + 1, v, visits) }
    writes = Writes.new
    pages = []
    scope::Issue.define_singleton_method(:find_by_sql) do |(sql, binds)|
      raise "unbounded refill" if pages.size > rows.size
      seen = binds.fetch(:seen, [])
      raise "wrong exclusion" unless sql.include?("AND id NOT IN (:seen)") == !seen.empty?
      excluded = seen + writes.map(&:first)
      page = rows.reject { excluded.include?(_1.id) }.first(binds.fetch(:email_limit))
      pages << page
      page
    end
    sub = Sub.new(1, 2, nil, limit, writes)
    scope::IssueAssigner.new(nil, [sub], can_access_network: true).assign!
    [writes, visits, pages]
  end

  def replay(tmp, scope)
    src = +"import BatchRefill\nopen Sigfactory.BatchRefill\n"
    count = 0
    (0..4).each do |size|
      [nil, false, true].repeated_permutation(size) do |bits|
        (0..4).each do |limit|
          writes, visits, pages = run(scope, bits, limit)
          ids = bits.each_index.select { bits[_1] }.first(limit).map(&:succ)
          last = limit.zero? ? 0 : (ids.size == limit ? ids.last : size)
          raise "wrong visits #{[bits, limit, visits, last].inspect}" unless visits == (1..last).to_a
          raise "wrong queue" unless writes.reject(&:last).map(&:first) == ids
          input = pages.map do |page|
            rows = page.map { |r| "⟨#{r.id}, #{r.verdict.nil? ? 'none' : "some #{r.verdict}"}⟩" }
            "[#{rows.join(', ')}]"
          end
          output = writes.map { |id, flag| "(#{id}, #{flag})" }
          src << "example : refill #{limit} [#{input.join(', ')}] = [#{output.join(', ')}] := rfl\n"
          count += 1
        end
      end
    end
    src << "#print axioms order_count\n#print axioms page_bound\n"
    src << "#print axioms fills\n#print axioms erase_deferred\n#print axioms exact\n"
    FileUtils.cp(File.expand_path("../lean/BatchRefill.lean", __dir__), tmp)
    file = File.join(tmp, "BatchReplay.lean")
    File.write(file, src)
    runner = File.expand_path("../../bin/lean-run", __dir__)
    log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => tmp }, runner, "--check", file)
    raise log[0, 500] unless status.success? && !log.include?("sorryAx")
    puts "#{count} batch cases matched"
  end

  def check(root)
    Dir.mktmpdir do |tmp|
      dir = File.join(tmp, "app/models")
      FileUtils.mkdir_p(dir)
      %w[issue issue_assigner].each { |name| FileUtils.cp(File.join(root, "app/models/#{name}.rb"), dir) }
      %w[skip_missing_repo batch_refill].each do |name|
        log, status = Open3.capture2e("git", "apply", File.join(__dir__, "#{name}.patch"), chdir: tmp)
        raise log unless status.success?
        if name == "skip_missing_repo"
          old = load_assigner(tmp, CheckSkipMissingRepo::AFTER.fetch("issue_assigner"))
          raise "missing counterexample" unless run(old, [nil, true], 1).first.empty?
        end
      end
      replay(tmp, load_assigner(tmp, "032af25980a50f3609dd3f31f42246e429e354a842da19df830f1cb7367ce79d"))
    end
  end
end

BatchReplay.check(ARGV.fetch(0)) if $PROGRAM_NAME == __FILE__

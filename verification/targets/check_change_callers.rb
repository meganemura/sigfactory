# frozen_string_literal: true

# Compare the full finite input grid with Lean, including unobserved branches
# in each individual run. The source-to-model correspondence is reviewed.
require_relative "check_nil_association"

module CheckChangeCallers
  module_function

  FILES = {
    "issue.rb" => CheckNilAssociation::APP.fetch("app/models/issue.rb"),
    "repo.rb" => CheckNilAssociation::APP.fetch("app/models/repo.rb"),
    "github_fetcher/issue.rb" => "f07781f06a95b7502d463c3dba041dc179a70de30ae2118bf28cf2c519b0400e",
    "github_fetcher/issue_comments.rb" => "83666795601d892a9fe8481e1efa64fce3aaf585bb4979a56396ff0175cd82f1",
    "github_fetcher/resource.rb" => "130e34e65f7bf72adf82f94a4624806c1d3a0045f7777ec9b2fb782b0171e2d7"
  }.freeze
  CASES = [false, true].repeated_permutation(4).to_a.freeze
  METHODS = %w[fetcher comments_fetcher].freeze

  def literal(value)
    raise "invalid trace label" unless value.is_a?(String) && value.match?(/\A[a-zA-Z0-9_@\/]+\z/)
    value.to_json
  end

  def certificate(data)
    source = +"import ChangeCallers\nopen Sigfactory.ChangeCallers\n"
    %w[before after].each do |version|
      calls = data.fetch(version)
      raise "wrong methods" unless calls.keys.sort == METHODS.sort
      METHODS.each do |method|
        rows = calls.fetch(method)
        raise "incomplete or reordered inputs" unless rows.map { _1.fetch("inputs") } == CASES
        rows.each do |row|
          cached = row.fetch("cached")
          raise "invalid cache" unless [true, false].include?(cached)
          events = row.fetch("events").map { literal(_1) }.join(", ")
          args = row.fetch("inputs").join(", ")
          source << "example : run #{method == 'comments_fetcher'} #{version == 'after'} ⟨#{args}⟩ = " \
                    "⟨[#{events}], #{literal(row.fetch('result'))}, #{cached}⟩ := rfl\n"
        end
      end
    end
    source << "#print axioms reaches_iff\n#print axioms changed_iff\n#print axioms cache_success_preserved\n"
  end

  def verify(root, data)
    raise "unexpected runtime" unless data.fetch_values("ruby", "rails") == %w[3.4.10 8.1.4.1]
    dir = File.join(root, "app/models")
    raise "source mismatch" unless data.fetch("files") == FILES &&
      FILES.all? { |name, digest| Digest::SHA256.file(File.join(dir, name)).hexdigest == digest }
    method = File.binread(File.join(dir, "issue.rb")).lines[58, 3].join
    raise "wrong edit" unless data.fetch("edit") == method.sub("repo.name", "repo&.name")
    source = certificate(data)
    Dir.mktmpdir do |tmp|
      %w[NilAssociation SafeNavigationChange ChangeCallers].each do |name|
        FileUtils.cp(File.expand_path("../lean/#{name}.lean", __dir__), tmp)
      end
      file = File.join(tmp, "CallerReplay.lean")
      File.write(file, source)
      runner = File.expand_path("../../bin/lean-run", __dir__)
      log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => tmp }, runner, "--check", file)
      raise log unless status.success? && !log.include?("sorryAx")
    end
    METHODS.to_h do |key|
      pairs = data.fetch("before").fetch(key).zip(data.fetch("after").fetch(key))
      changed = pairs.reject { |before, after| before == after }
      [key, { pairs: pairs.size, reached: pairs.count { |a, _| a.fetch("events").include?("repo_name") },
              changed: changed.map { |a, b| [a.fetch("inputs"), a.fetch("result"), b.fetch("result")] },
              fixed: pairs.count { |a, b| !a.fetch("cached") && b.fetch("cached") } }]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(CheckChangeCallers.verify(ARGV.fetch(0), JSON.load_file(ARGV.fetch(1))))
end

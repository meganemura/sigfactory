# frozen_string_literal: true

require "digest"
require "json"
require "open3"
require "prism"
require "tmpdir"
require "fileutils"

module CheckFinding
  PIN = "693a4a351e7ccd51daf97ca45519c61f3d5b4126bb011c76c01a46e8b3c4128f"
  FALLBACK = [%w[call ActiveRecord::AttributeMethods], %w[call ActiveModel::AttributeMethods],
              %w[c_call BasicObject]].freeze
  module_function

  def expression(text)
    parsed = Prism.parse(text)
    raise "invalid Ruby" unless parsed.success?
    owner = parsed.value.statements.body.grep(Prism::ClassNode).find { _1.name == :Repo }
    methods = owner.body.body.grep(Prism::DefNode).select { !_1.receiver && _1.name == :repo_path }
    raise "expected one repo_path" unless methods.one?
    nodes = methods.first.body.body
    call = nodes.first
    unless nodes.one? && call.is_a?(Prism::CallNode) && call.name == :join && !call.block &&
           call.receiver.is_a?(Prism::ConstantReadNode) && call.receiver.name == :File && !call.safe_navigation?
      raise "unexpected outer call"
    end
    args = call.arguments.arguments
    read = args.last
    unless args.size == 2 && args.first.is_a?(Prism::StringNode) && args.first.unescaped == "repos" &&
           read.is_a?(Prism::CallNode) && read.variable_call? && read.name == :path
      raise "expected bare path as second argument"
    end
    [read.name.to_s, "File.#{call.name}", read.location.start_line]
  end

  # Derive the lookup independently of the exception name and backtrace.
  def lookup(sample)
    snapshot = sample.fetch("lookup")
    flags = snapshot.values_at("defined", "generated", "matched", "responds")
    raise "invalid lookup flags" unless flags.all? { _1 == true || _1 == false }
    raise "unexpected File binding" unless snapshot.fetch("file") == true
    flags.take(3) + [flags.last || snapshot.fetch("handlers") != FALLBACK.map(&:last)]
  end

  def verify(text, evidence)
    arg, outer, line = expression(text)
    raise "wrong pinned source" unless Digest::SHA256.hexdigest(text) == PIN && evidence.fetch("digest") == PIN
    observed = evidence.fetch("observed")
    control = evidence.fetch("control")
    flags = lookup(observed)
    raise "lookup can resolve" if flags.any?
    unless control.dig("lookup", "defined") == true && control.fetch("events") == [%w[c_call join]] &&
           control.fetch("outcome") == { "returned" => "repos/sample" }
      raise "control did not reach join"
    end
    expected = { "exception" => "NameError", "name" => arg, "receiver" => true, "line" => line }
    raise "runtime disagreement" unless observed.fetch("outcome") == expected && observed.fetch("events") == FALLBACK

    Dir.mktmpdir do |dir|
      FileUtils.cp(File.expand_path("../lean/MissingArgument.lean", __dir__), dir)
      file = File.join(dir, "Finding.lean")
      File.write(file, <<~LEAN)
        import MissingArgument
        open Sigfactory.MissingArgument
        def observed : Lookup := ⟨#{flags.join(", ")}⟩
        theorem repoPath :
            evaluate true #{arg.to_json} #{outer.to_json} observed = .missing #{arg.to_json} ∧
            ∀ name, evaluate true #{arg.to_json} #{outer.to_json} observed ≠ .dispatch name :=
          before_dispatch _ _ _ _ rfl rfl
        example : evaluate true "path" "File.join" { observed with definedMethod := true } =
            .dispatch "File.join" := rfl
        #print axioms repoPath
      LEAN
      runner = File.expand_path("../../bin/lean-run", __dir__)
      log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
      raise log unless status.success? && !log.include?("sorryAx")
    end
    { status: "verified", key: "Repo#repo_path", call: "Repo.new.repo_path",
      target: "CodeTriage b1041cb", location: "app/models/repo.rb:#{line}", before: outer,
      theorem: "Sigfactory.MissingArgument.before_dispatch", evidence: evidence,
      scope: "Direct invocation on a fresh test object with the observed stable lookup and ordinary bare-call semantics" }
  end
end

if $PROGRAM_NAME == __FILE__
  text = File.binread(File.join(ARGV.fetch(0), "app/models/repo.rb"))
  puts JSON.pretty_generate(CheckFinding.verify(text, JSON.load_file(ARGV.fetch(1))))
end

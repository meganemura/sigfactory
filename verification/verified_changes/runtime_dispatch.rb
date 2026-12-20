# frozen_string_literal: true

require_relative "dispatch_audit"
require "fileutils"

module VerifiedChanges
  module RuntimeDispatch
    module_function

    PIN = "264d5897677300c3bea944ac4e6aa5fa54bf1d62"
    Audit = DispatchAudit

    def snapshot(repo, dir)
      Dir.mkdir(dir)
      archive = File.join(dir, "snapshot.tar")
      raise "missing Lobsters revision" unless system("git", "-C", repo, "archive", "-o", archive, PIN)
      raise "archive failed" unless system("tar", "-xf", archive, "-C", dir)
      FileUtils.cp("#{dir}/config/database.yml.sample", "#{dir}/config/database.yml")
    end

    def boot(dir, ruby)
      output = File.join(dir, "observation.json")
      env = { "HOME" => dir, "PATH" => "#{File.dirname(ruby)}:/usr/bin:/bin", "RAILS_ENV" => "test",
              "LD_LIBRARY_PATH" => File.expand_path("../lib", File.dirname(ruby)),
              "BUNDLE_FROZEN" => "true", "DISABLE_BOOTSNAP" => "1" }
      _, error, status = Open3.capture3(env, ruby, "--disable-gems", File.join(__dir__, "rails_probe.rb"),
                                       output, chdir: dir, unsetenv_others: true)
      raise "test boot or observation failed: #{error.lines.first}" unless status.success?
      JSON.parse(File.read(output), symbolize_names: true)
    end

    def observe(site, row, edited)
      title = site[:method] == :title=
      names = title ? %w[to_s strip] : %w[to_s]
      names << (edited ? "gsub!" : "gsub")
      names << "gsub" if title
      events = row.fetch(:events)
      return unless row[:file] == site[:file] && events.map { _1[:selector] } == names &&
                    events.all? { _1[:line] == site[:line] }
      slots = events.map { _1.fetch(:slots) }
      slots.pop if title
      slots.unshift(slots.first) unless title
      slots
    end

    def verify(report, before, after)
      raise "runtime mismatch" unless [before, after].all? { _1[:ruby] == report[:ruby] } &&
                                      before[:rails] == after[:rails]
      lean = +"import OwnedDispatch\nopen OwnedDispatch\n"
      results = report[:sites].each_with_index.map do |site, i|
        name = site[:method]
        pat = Audit::TARGETS.fetch(name)
        ref = report[:reference_prefixes].fetch(pat)
        old = observe(site, before[:rows].fetch(name), false)
        new_slots = observe(site, after[:rows].fetch(name), true)
        # Never combine runs if conversion or producer changed between boots.
        unless old && new_slots && old.take(2) == new_slots.take(2)
          next { method: name, status: "invalidated", reason: "missing or inconsistent trace" }
        end
        actual = old + [new_slots.last]
        same = actual == ref
        lean << <<~LEAN
          def clean#{i} : Calls := #{Audit.chains(ref)}
          def observed#{i} : Calls := #{Audit.chains(actual)}
          theorem baseline#{i} : valid clean#{i} .#{pat} = true := by decide
          theorem guard#{i} : unchanged clean#{i} observed#{i} = #{same} := by decide
        LEAN
        if same
          lean << "def replay#{i} := checked (guarded baseline#{i} observed#{i} guard#{i})\n#print axioms replay#{i}\n"
        end
        { method: name, status: same ? "reusable" : "invalidated", expected: ref, observed: actual }
      end
      Constructor.verify(lean, models: Audit::MODELS)
      results
    end

    def edge(row, file)
      data = row.fetch(:edge)
      tree = Prism.parse_file(file).value
      method = tree.breadth_first_search { _1.is_a?(Prism::DefNode) && _1.name == :fix_bogus_chars }
      assignment = method.body.body.first
      raise "expected self.title=" unless assignment.is_a?(Prism::CallNode) &&
        assignment.receiver.is_a?(Prism::SelfNode) && assignment.name == :title=
      rhs = assignment.arguments.arguments.fetch(0)
      raise "expected direct join" unless rhs.is_a?(Prism::CallNode) && rhs.name == :join &&
        rhs.message_loc.start_line == data[:line] && data[:producer] == "Array#join"
      "⟨⟨[.body 6], 0⟩, #{Integer(data.fetch(:returned))}, #{Integer(data.fetch(:argument))}⟩"
    end

    def callback(report, original, edited, before, after)
      site = report[:sites].find { _1[:method] == :title= }
      a, b = [before, after].map { _1.fetch(:rows).fetch(:callback) }
      old = observe(site, a, false)
      fresh = observe(site, b, true)
      raise "callback dispatch drift" unless old && fresh && old.take(2) == fresh.take(2)
      ref = report[:reference_prefixes].fetch(:punctuationEnd)
      code = <<~LEAN
        import CallerInput
        open CallerInput OwnedDispatch
        def firstRun : Edge := #{edge(a, File.join(original, site[:file]))}
        def secondRun : Edge := #{edge(b, File.join(edited, site[:file]))}
        def clean : Calls := #{Audit.chains(ref)}
        def actual : Calls := #{Audit.chains(old + [fresh.last])}
        theorem baseline : valid clean .punctuationEnd = true := by decide
        def replay := throughSetter (a := firstRun) (b := secondRun) (by decide) (by decide)
          (guarded baseline actual (by decide))
        #print axioms replay
      LEAN
      Constructor.verify(code, models: Audit::MODELS + ["CallerInput"])
      { caller: "Story#fix_bogus_chars", status: "verified under core contracts" }
    end

    def run(repo, ruby)
      Dir.mktmpdir do |tmp|
        original, edited = %w[original edited].map do |label|
          File.join(tmp, label).tap { snapshot(repo, _1) }
        end
        report = Audit.report(original, ruby)
        _, positions = Audit.audit_source(edited)
        report[:sites].group_by { _1[:file] }.each do |file, sites|
          path = File.join(edited, file)
          bytes = File.binread(path)
          sites.map { positions.fetch(_1[:method]).first }.sort.reverse_each do |offset|
            raise "wrong selector" unless bytes.byteslice(offset - 4, 4) == "gsub"
            bytes.insert(offset, "!")
          end
          File.binwrite(path, bytes)
        end
        before = boot(original, ruby)
        after = boot(edited, ruby)
        { revision: PIN, sites: verify(report, before, after),
          callback: callback(report, original, edited, before, after), original: before, edited: after }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby runtime_dispatch.rb LOBSTERS_GIT MATCHING_RUBY" unless ARGV.size == 2
  result = VerifiedChanges::RuntimeDispatch.run(*ARGV.map { File.expand_path(_1) })
  puts JSON.pretty_generate(result)
  exit 1 unless result[:sites].all? { _1[:status] == "reusable" }
end

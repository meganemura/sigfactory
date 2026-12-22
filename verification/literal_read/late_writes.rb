# frozen_string_literal: true

require "test_helper"
require "digest"
require "json"
require "open3"
require "rbs"

# Run from the candidate checkout. Use a fresh manifest directory for each run.
class LateWrites < Minitest::Test
  HOOK = <<~SRC
    def self.method_added(name)
      public_send(name, :VERIFY_LIMIT, false)
    end
    method_added(:const_defined?)
  SRC

  CASES = {
    proc_write: [nil, ":const_set.to_proc.call(RefUse, :VERIFY_LIMIT, false)"],
    sent: [nil, "RefUse.send(:const_set, :VERIFY_LIMIT, false)"],
    implicit: [nil, "class RefUse\n  def const_set = 42\nend"],
    direct: ["limits.rules", 'load Rails.root.join("config", "limits.rules")'],
    local: ["limits.rules", "file = Rails.root.join('config', 'limits.rules')\nload file"],
    bare: ["limits", 'load Rails.root.join("config", "limits")'],
    ruby: ["limits.rb", 'load Rails.root.join("config", "limits.rb")']
  }.freeze

  # Isolate load resolution from the unrelated dynamic load in Shop.
  FOCUSED = ENV["LITERAL_LOAD_CONTROL"] == "1"
  STABLE = %i[scalar glob_unchanged].freeze
  GLOB = 'Dir.glob("#{Rails.root}/config/limits*.rb")'
  EXTRA = {
    public_method: [nil, 'method(:load).call("public/limits.rules")'],
    public_direct: [nil, 'load Rails.root.join("public", "limits.rules")'],
    loader_method: [nil, 'method(:load).call("config/limits.rules")'],
    loader_each: [nil, '%w[config/limits.rules].each(&method(:load))'],
    loader_bind: [nil, 'Kernel.instance_method(:load).bind_call(self, "config/limits.rules")'],
    glob_unchanged: [nil, GLOB + '.each { |path| load path }'],
    glob_direct: [nil, 'load Rails.root.join("config", "limits.rules")'],
    glob_mutated: [nil, GLOB + '.each { |path| path.sub!("config/limits.rb", "config/limits.rules"); load path }'],
    scalar: [nil, "nil"],
    skipped: CASES.fetch(:ruby),
    suffix: CASES.fetch(:ruby)
  }.freeze

  (FOCUSED ? CASES.merge(EXTRA) : CASES).each do |name, (file, action)|
    define_method("test_#{name}") do
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        if FOCUSED
          config = File.join(root, "config/application.rb")
          lines = File.readlines(config)
          kept = lines.reject { |line| line.include?("**/*_override.rb") && line.include?("each { load _1 }") }
          assert_equal 1, lines.size - kept.size
          File.write(config, kept.join)
        end
        File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
        Probe.write(root, "app/models/ref_use.rb", <<~SRC)
          class RefUse
            VERIFY_LIMIT = 90
            def self.read = VERIFY_LIMIT
            #{HOOK if name == :implicit}
          end
        SRC
        if name.to_s.start_with?("public_")
          Probe.write(root, "public/limits.rules", "RefUse.const_set(%i[VERIFY_LIMIT].first, false)\n")
        elsif name.to_s.start_with?("glob_", "loader_")
          Probe.write(root, "config/limits.rb", "puts :loaded_original_path\n")
          Probe.write(root, "config/limits.rules", "RefUse.const_set(%i[VERIFY_LIMIT].first, false)\n")
        end
        if file
          text = +"RefUse.const_set(:VERIFY_LIMIT, false)\n"
          text << "__END__\n" << "a" * 1_000_000 if %i[skipped suffix].include?(name)
          Probe.write(root, "config/#{file}", text)
        end
        Probe.write(root, "lib/config/limits.rb", "# unrelated\n") if name == :suffix
        Probe.write(root, "lib/tasks/limits.rake", "task :refresh_limits do\n#{action}\nend\n")
        observe(root, name)
        File.open(File.join(root, Sigfactory::Init::CONFIG), "a") do |config|
          config.puts "\nSigfactory.types_from_bodies = true"
        end
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, out + err
        inspect_output(File.join(root, "sig/sigfactory"), name)
      end
    end
  end

  def observe(root, name)
    script = <<~SRC
      require_relative "config/environment"
      Rails.application.eager_load!
      require "rake"
      Rails.application.load_tasks
      before = RefUse.read
      Rake::Task[:refresh_limits].invoke
      p [before, RefUse.read]
    SRC
    out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
    assert ok.success?, err
    assert_includes out.lines.map(&:strip), "loaded_original_path" if name == :glob_unchanged
    assert_equal(STABLE.include?(name) ? "[90, 90]" : "[90, false]", out.lines.last.strip)
  end

  def inspect_output(dir, name)
    if (dest = ENV["LITERAL_MANIFEST_DIR"])
      files = Dir.glob("**/*.rbs", base: dir).sort
      hashes = files.to_h { |path| [path, Digest::SHA256.file(File.join(dir, path)).hexdigest] }
      File.open(File.join(dest, "#{name}.json"), "wx") { |io| io.puts JSON.pretty_generate(hashes) }
    end
    declarations = RBS::Parser.parse_signature(File.read(File.join(dir, "ref_use.rbs"))).last
    owners = declarations.select { |d| d.name.to_s.delete_prefix("::") == "RefUse" }
    assert_equal 1, owners.size
    members = owners.first.members
    constants = members.grep(RBS::AST::Declarations::Constant).select { |c| c.name.to_s == "VERIFY_LIMIT" }
    readers = members.grep(RBS::AST::Members::MethodDefinition).select { |m| m.name == :read && m.kind == :singleton }
    assert_equal 1, readers.size
    returns = readers.first.overloads.map { |o| o.method_type.type.return_type.to_s }
    expected = STABLE.include?(name) && ENV["SIGFACTORY_LITERAL_CONSTANTS"] == "1" ? "::Integer" : "untyped"
    assert_equal [[expected], [expected]], [constants.map { |c| c.type.to_s }, returns], name.to_s
  end
end

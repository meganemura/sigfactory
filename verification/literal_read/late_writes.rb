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

  {
    proc_write: [nil, ":const_set.to_proc.call(RefUse, :VERIFY_LIMIT, false)"],
    sent: [nil, "RefUse.send(:const_set, :VERIFY_LIMIT, false)"],
    implicit: [nil, "class RefUse\n  def const_set = 42\nend"],
    direct: ["limits.rules", 'load Rails.root.join("config", "limits.rules")'],
    local: ["limits.rules", "file = Rails.root.join('config', 'limits.rules')\nload file"],
    bare: ["limits", 'load Rails.root.join("config", "limits")'],
    ruby: ["limits.rb", 'load Rails.root.join("config", "limits.rb")']
  }.each do |name, (file, action)|
    define_method("test_#{name}") do
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
        Probe.write(root, "app/models/ref_use.rb", <<~SRC)
          class RefUse
            VERIFY_LIMIT = 90
            def self.read = VERIFY_LIMIT
            #{HOOK if name == :implicit}
          end
        SRC
        Probe.write(root, "config/#{file}", "RefUse.const_set(:VERIFY_LIMIT, false)\n") if file
        Probe.write(root, "lib/tasks/limits.rake", "task :refresh_limits do\n#{action}\nend\n")
        observe(root)
        File.open(File.join(root, Sigfactory::Init::CONFIG), "a") do |config|
          config.puts "\nSigfactory.types_from_bodies = true"
        end
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, out + err
        inspect_output(File.join(root, "sig/sigfactory"), name)
      end
    end
  end

  def observe(root)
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
    assert_equal "[90, false]", out.lines.last.strip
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
    assert_equal [["untyped"], ["untyped"]], [constants.map { |c| c.type.to_s }, returns], name.to_s
  end
end

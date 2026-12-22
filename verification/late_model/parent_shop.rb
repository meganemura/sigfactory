# frozen_string_literal: true

# Run from the checkout under test. ONE=eager, direct or late.
# LOAD=1 uses load instead of require_relative. CHECK_PRECISION=1 checks the control too.
require "test_helper"
require "open3"

class ParentLookup < Minitest::Test
  def test_eager_and_late
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      app = File.join(root, "config/application.rb")
      File.write(app, File.read(app).sub(/^    config\.to_prepare do\n.*?^    end\n/m, ""))
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.infer_types = true" }
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      target = ENV.fetch("ONE", "late")
      raise ArgumentError unless %w[eager direct late].include?(target)

      [target, "control"].each do |name|
        parent = "Base#{name.capitalize}"
        child = "Sub#{name.capitalize}"
        Probe.write(root, "app/models/base_#{name}.rb", <<~SRC)
          class #{parent}
            def title_#{name} = "t"
            def label_#{name} = title_#{name}
          end
        SRC
        next if name == "control"
        base = parent
        expression = name == "direct" ? base : "[#{base}][0]"
        folder = name == "eager" ? "app/models" : "tmp/generated"
        Probe.write(root, "#{folder}/sub_#{name}.rb", <<~SRC)
          class #{child} < #{expression}
            def title_#{name} = 1
          end
        SRC
      end
      unless target == "eager"
        path = "tmp/generated/sub_#{target}.rb"
        statement = ENV["LOAD"] == "1" ? "load Rails.root.join(#{path.inspect})" : "require_relative \"../../#{path}\""
        Probe.write(root, "app/models/installer.rb", "class Installer; def self.run; #{statement}; end; end")
      end
      script = <<~'SRC'
        require "./config/environment"
        Rails.application.eager_load!
        abort if defined?(SubLate) || defined?(SubDirect)
        Installer.run unless ARGV.first == "eager"
        p [Object.const_get("Sub#{ARGV.first.capitalize}").new.public_send("label_#{ARGV.first}"), BaseControl.new.label_control]
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, target, chdir: root) }
      assert ok.success?, err
      assert_equal [1, "t"].inspect, out.lines.last.strip
      status, msg, log = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, msg + log
      workspace = Sigfactory::Workspace.new(root)
      facts = workspace.facts
      assert workspace.send(:other_texts, []).key?(path), path if path
      child = facts.namespaces.find { _1.name.delete_prefix("::") == "Sub#{target.capitalize}" }
      target == "eager" ? assert_equal("BaseEager", child.superclass) : assert_nil(child)
      results = [target, "control"].map do |name|
        file = File.join(root, "sig/sigfactory/base_#{name}.rbs")
        row = File.readlines(file).find { _1.include?("def label_#{name}:") }
        [name, row.strip.split.last]
      end
      p results
      assert_equal "untyped", results.first.last
      assert_equal "::String", results.last.last if target == "eager" || ENV["CHECK_PRECISION"] == "1"
    end
  end
end

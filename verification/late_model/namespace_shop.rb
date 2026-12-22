# frozen_string_literal: true

# Run from the checkout under test with bundle exec ruby -Itest PATH.
require "test_helper"
require "open3"

class LateNamespace < Minitest::Test
  def test_lexical_parents
    check_parents("", "BaseShadow = BaseNested")
  end

  def test_inherited_constant
    check_parents("module ParentNames; BaseShadow = BaseNested; end", "include ParentNames")
  end

  def check_parents(before, inside)
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      config = File.join(root, "config/application.rb")
      File.write(config, File.read(config).sub(/^    config\.to_prepare do\n.*?^    end\n/m, ""))
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.infer_types = true" }
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      names = %w[direct nested rooted alias chain shadow control]
      names.each do |name|
        Probe.write(root, "app/models/base_#{name}.rb", <<~SRC)
          class Base#{name.capitalize}
            def title = "t"
            def label = title
          end
        SRC
      end
      Probe.write(root, "app/models/installer.rb", <<~SRC)
        class Installer
          def self.run
            require_relative "../../tmp/generated/children.rb"
          end
        end
      SRC
      Probe.write(root, "tmp/generated/children.rb", <<~SRC)
        class Direct < BaseDirect
          def title = 1
        end
        #{before}
        module LateSpace
          #{inside}
          class Nested < BaseShadow
            def title = 2
          end
          class Rooted < ::BaseRooted
            def title = 3
          end
        end
        ParentAlias = BaseAlias
        class ViaAlias < ParentAlias
          def title = 4
        end
        class Middle < BaseChain; end
        class LastChild < Middle
          def title = 5
        end
      SRC
      script = <<~'SRC'
        require "./config/environment"
        Rails.application.eager_load!
        abort if defined?(LateSpace)
        Installer.run
        classes = [Direct, LateSpace::Nested, LateSpace::Rooted, ViaAlias, LastChild, BaseShadow, BaseControl]
        p classes.map { |k| [k.instance_method(:label).owner.name, k.new.label] }
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      owners = names.map { |name| "Base#{name.capitalize}" }
      assert_equal owners.zip([1, 2, 3, 4, 5, "t", "t"]).inspect, out.lines.last.strip
      status, msg, log = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, msg + log
      results = names.map do |name|
        file = File.join(root, "sig/sigfactory/base_#{name}.rbs")
        File.readlines(file).find { _1.include?("def label:") }.strip.split.last
      end
      p names.zip(results)
      assert_equal ["untyped"] * 5, results.take(5)
      assert_equal ["::String"] * 2, results.last(2) if ENV["CHECK_PRECISION"] == "1"
    end
  end
end

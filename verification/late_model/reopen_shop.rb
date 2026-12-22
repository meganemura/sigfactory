# frozen_string_literal: true

# Run from the checkout under test with bundle exec ruby -Itest PATH.
require "test_helper"
require "open3"

class ReopenShop < Minitest::Test
  def test_same_host_different_lexical_parent
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      config = File.join(root, "config/application.rb")
      File.write(config, File.read(config).sub(/^    config\.to_prepare do\n.*?^    end\n/m, ""))
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.infer_types = true" }
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      %w[outer inner].each do |side|
        Probe.write(root, "app/models/base_#{side}.rb", <<~SRC)
          class Base#{side.capitalize}
            def title = "t"
            def label = title
          end
        SRC
      end
      Probe.write(root, "app/models/installer.rb", <<~SRC)
        class Installer
          def self.run
            require_relative "../../tmp/generated/host.rb"
          end
        end
      SRC
      forms = ["module Scope; class Host; BODY; end; end", "class Scope::Host; BODY; end"]
      observations = [0, 1, 0].map do |i|
        child = "class Child < Parent; def title = 1; end"
        Probe.write(root, "tmp/generated/host.rb", <<~SRC)
          module SharedNames
            Parent = BaseInner
          end
          module Scope
            Parent = BaseOuter
            class Host
              include SharedNames
            end
          end
          #{forms[i].sub("BODY", child)}
        SRC
        script = <<~'SRC'
          require "./config/environment"
          Rails.application.eager_load!
          Installer.run
          k = Scope::Host::Child
          p [Scope::Host.ancestors.take(2).map(&:name), k.instance_method(:label).owner.name, k.new.label]
        SRC
        out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
        assert ok.success?, err
        owner = %w[BaseOuter BaseInner].fetch(i)
        assert_equal [["Scope::Host", "SharedNames"], owner, 1].inspect, out.lines.last.strip
        status, msg, log = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, msg + log
        types = %w[outer inner].map do |side|
          file = File.join(root, "sig/sigfactory/base_#{side}.rbs")
          File.readlines(file).find { _1.include?("def label:") }.strip.split.last
        end
        p [owner, types]
        types
      end
      assert_equal observations.first, observations.last
      assert_equal %w[untyped untyped untyped], observations.each_with_index.map { |types, i| types[i % 2] }
      if ENV["CHECK_PRECISION"] == "1"
        assert_equal ["::String"] * 3, observations.each_with_index.map { |types, i| types[1 - i % 2] }
      end
    end
  end
end

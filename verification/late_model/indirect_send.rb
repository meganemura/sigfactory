# frozen_string_literal: true

# Run from the target checkout with bundle exec ruby -Itest PATH.
# BIN_FORM=1 isolates indirect dispatch in a plain Ruby script.
# Kept is a precision control. Declining it is allowed.

require "test_helper"
require "open3"
class ErbDispatch < Minitest::Test
  def test_dispatch
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.infer_types = true\nSigfactory.check_templates = true" }
      Probe.write(root, "app/services/badge.rb", <<~RB)
        class Badge
          def label
            [scaled("a"), nested("a"), boxed("a"), direct("a"), kept("a")]
          end
          private
          def scaled(size) = size
          def nested(size) = size
          def boxed(size) = size
          def direct(size) = size
          def kept(size) = size
        end
      RB
      template = "app/views/loose/_shown.html.erb"
      body = <<~ERB
        <% obj = Badge.new %>
        <%= obj.send(:sca.to_s + "led", 1) %>
        <%= obj.public_send(:send, ["nes", "ted"].join, 2) %>
        <%= obj.method(:send).call(["bo", "xed"].join, 3) %>
        <%= obj.send(:direct, 4) %>
      ERB
      plain = ENV["BIN_FORM"] == "1"
      if plain
        template = "bin/badge_probe"
        body = body.lines.reject { _1.include?(":sca.to_s") }.join.gsub(/<%=?|%>/, "")
      end
      Probe.write(root, template, body)
      program = <<~RB
        require "erb"
        require_relative "app/services/badge"
        raise unless Badge.new.label == ["a"] * 5
        values = []
        trace = TracePoint.new(:return) { |t| values << [t.method_id, t.return_value] if t.defined_class == Badge }
        trace.enable do
          if #{plain}
            load "#{template}"
          else
            ERB.new(File.read("#{template}")).result(binding)
          end
        end
        p values
      RB
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", program, chdir: root) }
      assert ok.success?, err
      expected = [[:nested, 2], [:boxed, 3], [:direct, 4]]
      expected.unshift([:scaled, 1]) unless plain
      assert_equal expected.inspect, out.strip
      puts out
      status, msg, log = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, msg + log
      lines = File.readlines(File.join(root, "sig/sigfactory/badge.rbs")).grep(/def (scaled|nested|boxed|direct|kept):/)
      puts lines
      assert_equal 5, lines.size
      tested = lines.select { |line| expected.any? { |name, _| line.include?("def #{name}:") } }
      assert_equal expected.size, tested.size
      assert_empty tested.grep(/\(::String size| -> ::String$/)
    end
  end
end

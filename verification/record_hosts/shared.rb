# frozen_string_literal: true

require "test_helper"
require "open3"

class SharedRecordHost < Minitest::Test
  %i[control extend include attach].each do |mode|
    define_method("test_#{mode}") do
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
        append = lambda do |name, src|
          File.open(File.join(root, "app/models/#{name}.rb"), "a") { |f| f.puts "\n#{src}" }
        end
        append.call("concerns/labelled", "module Labelled\n  def badge = token_name\nend")
        %w[Coupon Customer Order].each do |name|
          append.call(name.downcase, "class #{name}\n  def token_name = '#{name}'\nend")
        end
        body = case mode
               when :control then "Coupon.new"
               when :include then "Order.send(:include, Labelled); Order.new"
               when :attach then "Order.attach(Labelled); Order.new"
               when :extend then "Badge"
               end
        Probe.write(root, "app/models/badge.rb", <<~SRC)
          #{"class << Order; alias attach include; end" if mode == :attach}
          class Badge
            #{"extend Labelled" if mode == :extend}
            def self.token_name = "Badge"
            def self.run = (#{body}).badge
          end
        SRC
        script = 'require_relative "config/environment"; Rails.application.eager_load!; puts Badge.run'
        out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
        assert ok.success?, err
        expected = { control: "Coupon", include: "Order", attach: "Order", extend: "Badge" }.fetch(mode)
        assert_equal expected, out.lines.last.strip
        code, msg, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, code, msg + err
        text = File.read(File.join(root, "sig/sigfactory/labelled.rbs"))
        listed = text.include?("%a{implemented_by: ::Coupon, ::Customer}\ninterface ::Labelled::_Shared")
        p [mode, expected, listed, text.lines.grep(/token_name/)]
        assert_equal mode == :control, listed
      end
    end
  end
end

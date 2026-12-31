# frozen_string_literal: true

require "tmpdir"
require "open3"

def sample(mask)
  label = mask[0] == 1 ? "label" : "name"
  prices = mask[1] == 1 ? "prices" : "items"
  note = mask[2] == 1 ? "note" : "cost"
  <<~RUBY
    class Basket0
      def pack_0 = { label: 'pear', prices: [1], note: 2 }
      def fruit_pear_0
        h = pack_0
        nil
        h[:label]
      end
    end
    class Basket1
      def pack_1 = { #{label}: 'pear', #{prices}: [1], #{note}: 2 }
      def fruit_pear_1
        h = pack_1
        h[:#{note}] = 'green'
        h[:#{label}]
      end
    end
  RUBY
end

root = File.expand_path("../../..", __dir__)
8.times do |mask|
  source = sample(mask)
  scope = Module.new
  scope.module_eval(source)
  raise unless scope.const_get(:Basket1).new.fruit_pear_1 == "pear"
  raise unless scope.const_get(:Basket0).new.fruit_pear_0 == "pear"

  Dir.mktmpdir do |dir|
    %w[config lib].each { |name| Dir.mkdir(File.join(dir, name)) }
    File.write(File.join(dir, "lib/basket.rb"), source)
    File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
    File.write(File.join(dir, "Steepfile"), "target :basket do\n  signature 'sig'\n  check 'lib'\nend\n")
    File.write(File.join(dir, "basket.gemspec"), <<~GEM)
      Gem::Specification.new do |s|
        s.name = "basket"
        s.version = "0.0.1"
        s.files = ["lib/basket.rb"]
      end
    GEM
    env = { "BUNDLE_GEMFILE" => File.join(root, "Gemfile") }
    output, status = Open3.capture2e(env, "bundle", "exec", "ruby", File.join(root, "exe/sigfactory"), "rbs", chdir: dir)
    raise output unless status.success?

    lines = File.readlines(File.join(dir, "sig/sigfactory/basket0.rbs"))
    line = lines.find { |row| row.include?("def fruit_pear_0:") }
    puts "#{mask.to_s(2).rjust(3, '0')} #{line.split(' -> ').last.strip}"
  end
end

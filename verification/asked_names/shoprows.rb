# usage: ruby shoprows.rb CASES.rb [CHECKOUT]: parameter and method rows decided for the classes a shop file writes
require "tmpdir"; require "json"; require "open3"; require "fileutils"
load ARGV[0]
co = ARGV[1] || ENV.fetch("SIGFACTORY"); probe = ENV.fetch("SIGFACTORY")
root = Dir.mktmpdir("asked-shop")
at_exit { FileUtils.remove_entry(root) }
out, st = Open3.capture2e({ "SIGFACTORY_CHECKER" => "steep" }.merge(defined?(ENVS) ? ENVS : {}), RbConfig.ruby, "-I", "#{co}/lib", "-I", "#{probe}/test", "#{probe}/bin/probe", "--shop-run", stdin_data: JSON.generate("root" => root, "shop" => SHOP, "config" => []), chdir: probe)
abort (out.lines.grep(/rror/).first(8) + out.lines.first(5)).join[0, 3000] unless st.success?
j = JSON.parse(File.read("#{root}/.sigfactory/results.json"))
names = SHOP["write"].values.flat_map { |t| t.scan(/^\s*(?:class|module) ([A-Z]\w*)/).flatten } | (defined?(EXTRA) ? EXTRA : [])
j["parameters"].each { |r| puts "P #{r["owner"].delete_prefix("::")}##{r["method"]}(#{r["parameter"]}) #{r["type"] ? "TYPED #{r["type"]}" : "- #{r["reason"].to_s[0, 170]}"}" if names.include?(r["owner"].delete_prefix("::")) }
j["methods"].each { |r| puts "M #{r["owner"].delete_prefix("::")}#{r["singleton"] ? "." : "#"}#{r["name"]} TYPED #{r["type"]}" if r["type"] && names.include?(r["owner"].delete_prefix("::")) } unless ENV["NOM"]
Dir["#{root}/sig/sigfactory/**/*.rbs"].sort.each { |f| File.foreach(f) { |l| puts "R #{File.basename(f)}: #{l.strip}" if l =~ /def (held_|größe|keep_|initialize:)/ && names.any? { |n| f.downcase.include?(n.downcase) } } } if ENV["RBS"]

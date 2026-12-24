# frozen_string_literal: true

# ruby write_second.rb DIR writes the forms of connection_second.rb as case
# files of bin/probe, as write_cases.rb does. A form with a gem gets the
# gem's folder under DIR, outside the shop, and a Gemfile and a lock that
# name it for production alone.
require "fileutils"
require_relative "forms"
require_relative "connection_second"
SHOP_FILES = File.expand_path("../../test/fixture/shop", __dir__)

def with_gem(files, folder)
  own, app = files.partition { |path, _| path.start_with?("gems/") }.map(&:to_h)
  own.each do |path, text|
    to = File.join(folder, path.delete_prefix("gems/"))
    FileUtils.mkdir_p(File.dirname(to))
    File.write(to, text)
  end
  needs = own.values.join.scan(/add_dependency "(\w+)"/).flatten.sort.map { "      #{_1}\n" }.join
  lock = "PATH\n  remote: #{folder}/legacy_store\n  specs:\n    legacy_store (1.0.0)\n#{needs}\n#{File.read("#{SHOP_FILES}/Gemfile.lock")}"
  lock = lock.sub(/^DEPENDENCIES\n(?:  [a-k].*\n)*/) { "#{_1}  legacy_store!\n" }.sub(/^CHECKSUMS\n(?:  [a-k].*\n)*/) { "#{_1}  legacy_store (1.0.0)\n" }
  app.merge("Gemfile" => "#{File.read("#{SHOP_FILES}/Gemfile")}gem \"legacy_store\", path: \"#{folder}/legacy_store\", group: :production\n", "Gemfile.lock" => lock)
end

NEW.each do |name, form|
  files = form[:write]
  files = with_gem(files, File.expand_path(File.join("gems_of", name), ARGV.fetch(0))) if files["Gemfile"]
  shop = { "config" => "Sigfactory.infer_types = true\n", "write" => files }
  File.write(File.join(ARGV.fetch(0), "#{name}_shop_cases.rb"), "# frozen_string_literal: true\nRUN = #{"(#{form[:run]})".inspect}.freeze\nSHOP = #{shop.inspect}.freeze\nCASES = [[#{name.inspect}, nil, \"7\", #{form[:target].inspect}]].freeze\n")
end

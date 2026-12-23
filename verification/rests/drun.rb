# frozen_string_literal: true
# Delegates in one booted copy of the shop. A form is [name, giver's body, target's body, expression with g, other files' text (optional)].
# GN is the giver (table orders, belongs_to :box), CN its target (table customers); N is the form's own number, so every name is its own.
# Prints the def that the giver got and what the call gave. A call that runs with arguments the def does not take is a hole.
#   ruby -Ilib drun.rb FORMS.rb APP [ONLY]
require "fileutils"; require "json"; require "open3"
tree = Dir.pwd; load File.expand_path(ARGV[0]); app = ARGV[1]; only = Regexp.new(ARGV[2] || "")
abort "#{app} is there" if File.exist?(app)
system(RbConfig.ruby, "-W0", File.expand_path("mkshop.rb", __dir__), tree, app, out: File::NULL) or abort "no shop"
forms = FORMS.select { _1[0].match?(only) }.map { |n, *t| [n, *t.map { |x| x&.gsub(/\bbox(?=\b|_)/, "boxN") }] }
JSON_ROWS = ->(at) { JSON.parse(File.read(File.join(app, ".sigfactory/results.json")))["methods"].select { _1["owner"] == "::G#{at}" && _1["takes"] }.map { "#{_1["name"]} takes #{_1["takes"]}" } }
own = ->(text, at) { text.gsub(/(?<![A-Z])N(?![A-Za-z])|(?<=[a-z_A-Z])N\b/) { at.to_s } }
under = ->(name) { name.gsub(/(?<=[a-z0-9])(?=[A-Z])/, "_").downcase }
runs = forms.each_with_index.map do |(_, giver, target, run, more), at|
  giver = "belongs_to :boxN, class_name: \"CN\", foreign_key: :customer_id, optional: true\n#{giver}" unless giver.include?("belongs_to :boxN") || giver.include?("has_many")
  texts = ["class GN < ApplicationRecord\n  self.table_name = \"orders\"\n#{giver}\nend\n", "class CN < ApplicationRecord\n  self.table_name = \"customers\"\n#{target}\nend\n"]
  more.to_s.scan(/^(?:class|module) .*?^end\n/m) { texts << _1 }
  texts.each { |text| text = own.(text, at); File.write(File.join(app, "app/models/#{under.(text[/(?:class|module) (\w+)/, 1])}.rb"), text) }
  own.(run, at)
end
File.write(File.join(app, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
env = { "SIGFACTORY_INTERFACES" => "1", "SIGFACTORY_CHECKER" => ENV.fetch("SIGFACTORY_CHECKER", "scarp"), "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "BUNDLER_VERSION" => nil, "RUBYOPT" => nil, "RUBYLIB" => nil }
out, ok = Open3.capture2e(env, "bundle", "exec", "ruby", "-W0", "-I#{tree}/lib", "#{tree}/exe/sigfactory", "rbs", chdir: app)
warn out.lines.last(ok.success? ? 1 : 15).join
exit 1 unless ok.success?
File.write(File.join(app, "tmp_forms.json"), JSON.generate(runs))
File.write(File.join(app, "tmp_go.rb"), <<~T)
  JSON.parse(File.read("tmp_forms.json")).each_with_index { |code, at| r = begin; ActiveRecord::Base.transaction { c = Customer.insert!({ name: "a", email: "b", created_at: Time.now, updated_at: Time.now }, returning: :id).first["id"]; c = c.to_s.to_i if c.is_a?(Integer); c = Customer.connection.select_value("select max(id) from customers"); g = Object.const_get("G\#{at}").find(Object.const_get("G\#{at}").insert!({ customer_id: c, status: "pending", created_at: Time.now, updated_at: Time.now }, returning: :id).first["id"]); r = eval(code).inspect[0, 60]; "ran \#{r}" }; rescue Exception => e; "\#{e.class} \#{e.message[0, 90]}"; end; puts "ROW \#{at} \#{r.tr("\\n", " ")}" }
T
log = Bundler.with_unbundled_env { Open3.capture2e({ "RAILS_ENV" => "development" }, "bin/rails", "runner", "tmp_go.rb", chdir: app).first }
ran = log.scan(/^ROW (\d+) (.*)/).to_h { [_1.to_i, _2] }
File.write(File.join(app, "tmp_log.txt"), log); warn "NO ROWS", log.lines.last(5) if ran.empty?
forms.each_with_index do |(name, *), at|
  text = File.read(File.join(app, "sig/sigfactory/g#{at}.rbs")) rescue text = ""
  names = own.(forms[at][1].scan(/delegate (.*?), to:/).flatten.join(" "), at).scan(/:([^\s,]+)/).flatten
  defs = text.lines.map(&:strip).select { |l| names.any? { |n| l.match?(/def (?:self\.)?`?(?:\w+_)?#{Regexp.escape(n)}`?: /) } }
  puts "#{name}\n     run #{runs[at]} => #{ran[at]}", JSON_ROWS.(at).map { "     #{_1}" }, defs.uniq.first(3).map { "     #{_1[0, 200]}" }
end

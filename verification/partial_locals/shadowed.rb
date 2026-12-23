# SIGFACTORY=<checkout> SHOP=<booted copy of test/fixture/shop> ruby shadowed.rb APP
# Renders partials that get a local named like a method of the view, then runs `sigfactory check` on them.
require "fileutils"; require "open3"
app = File.expand_path(ARGV.fetch(0)); tree = ENV.fetch("SIGFACTORY")
FileUtils.rm_rf(app); system("cp", "-a", ENV.fetch("SHOP"), app) or raise
write = ->(path, text) { FileUtils.mkdir_p(File.dirname(File.join(app, path))); File.write(File.join(app, path), text) }
# The name of the local => how the view passes it.
PASSED = {
  "session" => %(render "session", session: Order.first!), "flash" => %(render partial: "cards/flash", locals: { flash: Order.first! }),
  "heading" => %(render "heading", heading: Order.first!), "cookies" => %(render partial: "cards/cookies", collection: [Order.first!]),
  "params" => %(render partial: "cards/params", object: Order.first!), "request" => %(render "request", request: Order.first!),
  "controller" => %(render "controller", controller: Order.first!), "tag" => %(render partial: "cards/tag", collection: [Order.first!]),
  "record" => %(render "record", record: Order.first!), "amount" => %(render partial: "cards/amount", collection: [Order.first!], as: :amount)
}
PASSED.each_key { write.("app/views/cards/_#{_1}.html.erb", "[#{_1} <%= #{_1}.total.cents %>]\n") }
write.("app/views/cards/show.html.erb", PASSED.values.map { "<%= #{_1} %>\n" }.join)
write.("app/helpers/heading_helper.rb", "module HeadingHelper\n  def heading = \"Orders\"\nend\n")
write.("config/sigfactory.rb", File.read(File.join(app, "config/sigfactory.rb")) + "\nSigfactory.infer_types = true\n")
write.("go.rb", "Order.create!(customer: Customer.create!(name: \"a\"), total: 5)\nputs CardsController.renderer.render(\"cards/show\", layout: false)\n")
ran, = Open3.capture2e({ "BUNDLE_GEMFILE" => nil, "BUNDLER_VERSION" => nil, "RAILS_ENV" => "test" }, "bash", "-c", "bin/rails runner 'load \"db/schema.rb\"; load \"go.rb\"'", chdir: app)
FileUtils.rm_f(File.join(app, "go.rb"))
envs = { "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "SIGFACTORY_CHECKER" => ENV.fetch("SIGFACTORY_CHECKER", "scarp"), "BUNDLER_VERSION" => nil }
sf = ->(*args) { Open3.capture2e(envs, "bundle", "exec", "ruby", "-I#{tree}/lib", "#{tree}/exe/sigfactory", *args, chdir: app)[0] }
sf.("rbs"); said = sf.("check", "--no-baseline")
PASSED.each_key do |name|
  lines = said.lines.grep(%r{cards/_#{name}\.html\.erb:}).map { _1[/\] (.*)/, 1] }
  puts format("%-11s Ruby %-14s check %s", name, ran[/\[#{name} (.*)\]/, 1]&.then { "printed #{_1}" } || "raised", lines.empty? ? "says nothing" : lines.join("; "))
end

# Runs `check` on a form with a template of OtherController that calls hmtag(1, 2), and renders it.
require "tmpdir"; require "fileutils"
$LOAD_PATH.unshift(File.join(Dir.pwd, "test"), File.join(Dir.pwd, "lib"))
ENV["MT_NO_AUTORUN"] = "1"; require "minitest"; require "test_helper"
DESK = "class DeskController < ActionController::Base\n  helper_method :hmtag, :hmplain\n  def hmtag(size) = size.to_s\n  def hmplain(size) = size.to_s\nend\n"
OTHER = "class OtherController < ActionController::Base\n%s  def show\n%s  end\n  def hmtag(*s) = s.join\nend\n"
T = { "app/views/other/show.html.erb" => "<%%= hmtag(1, 2) %%>\n".gsub("%%", "%") }
F = {
  "b6" => T.merge("app/controllers/other_controller.rb" => format(OTHER, "", ""), "app/helpers/shared_helper.rb" => "module SharedHelper\n  include DeskController::HelperMethods\nend\n"),
  "b4" => T.merge("app/controllers/other_controller.rb" => format(OTHER, "", "    self.class.helper(DeskController::HelperMethods)\n")),
  "b8" => { "app/views/desk/show.html.erb" => T.values.first, "app/controllers/desk_controller.rb" => DESK, "app/controllers/other_controller.rb" => format(OTHER, "", ""), "app/helpers/desk_helper.rb" => "module DeskHelper\n  def controller = OtherController.new\nend\n" },
  "b7" => { "app/views/desk/show.html.erb" => T.values.first, "app/controllers/other_controller.rb" => format(OTHER, "", ""), "app/controllers/desk_controller.rb" => DESK.sub("  def hmplain", "  def view_context = super.tap { _1.assign_controller(OtherController.new) }\n  def hmplain") },
  "c9" => { "app/views/desk/show.html.erb" => T.values.first, "app/controllers/desk_controller.rb" => DESK.sub("  def hmtag", "  before_action { define_singleton_method(:hmtag) { |*s| s.join } }\n  def hmtag") },
  "b0" => { "app/views/desk/show.html.erb" => T.values.first, "app/controllers/other_controller.rb" => format(OTHER, "", "") },
  "b9" => { "app/views/desk/show.html.erb" => T.values.first, "app/controllers/other_controller.rb" => format(OTHER, "", ""), "app/helpers/desk_helper.rb" => "module DeskHelper\n  def hmtag(*s) = s.join\nend\n" }
}
ARGV.each do |name|
  Dir.mktmpdir do |dir|
    Shop.copy(dir, database: true)
    config = File.join(dir, "config/sigfactory.rb"); File.write(config, "#{File.read(config)}\nSigfactory.infer_types = true\n")
    { "app/controllers/desk_controller.rb" => DESK }.merge(F.fetch(name)).each { |path, text| FileUtils.mkdir_p(File.dirname(File.join(dir, path))); File.write(File.join(dir, path), text) }
    who = name.match?(/b[0789]|c/) ? "DeskController" : "OtherController"
    who == "DeskController" and File.write(File.join(dir, "app/controllers/desk_controller.rb"), File.read(File.join(dir, "app/controllers/desk_controller.rb")).sub("  def hmtag", "  def show; end\n  def hmtag"))
    File.write("/tmp/hmrun.rb", "s, h, b = #{who}.action(:show).call(Rack::MockRequest.env_for('/')); body = +''; b.each { body << _1 }; puts \"RUN \#{s} \#{body}\"\n")
    puts name, Bundler.with_unbundled_env { `cd #{dir} && BUNDLE_GEMFILE= bin/rails runner /tmp/hmrun.rb 2>&1 | tail -3` }
    p Shop.sigfactory(dir, "check")[0, 2]
  end
end

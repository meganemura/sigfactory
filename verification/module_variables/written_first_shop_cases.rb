# frozen_string_literal: true

# A concern whose before_action writes a variable, on controllers that write it before they read it,
# and ways by which the concern's reader still runs before the write or on an object without it.
# Each form has a controller, a concern, and a route of its own. ONLY names the forms of one shop.
# In the form of bin/probe.
CONTROLLER = lambda do |word, first: "", after: "", action: "render(plain: read_#{word}.inspect)", above: "ActionController::Base", name: "#{word.capitalize}sController"|
  "class #{name} < #{above}\n#{first}#{"  include #{word.capitalize}Reads\n" if above == "ActionController::Base"}#{after}\n  def show = #{action}\nend\n"
end
CONCERN = lambda do |word, included: "before_action :set_#{word}", more: ""|
  "module #{word.capitalize}Reads\n  extend ActiveSupport::Concern\n\n  included { #{included} }\n\n  private\n\n  def set_#{word}\n    @#{word} = \"x\"\n  end\n\n  def read_#{word} = @#{word}\n#{more}end\n"
end
FORMS = {
  "right" => {},
  "nested" => { "app/controllers/concerns/outer_reads.rb" => "module OuterReads\n  extend ActiveSupport::Concern\n  include NestedReads\nend\n", "app/controllers/nesteds_controller.rb" => "class NestedsController < ActionController::Base\n  include OuterReads\n\n  def show = render(plain: read_nested.inspect)\nend\n" },
  "helper" => { "app/mailers/helper_mailer.rb" => "class HelperMailer < ActionMailer::Base\n  helper HelperReads\n\n  def note = mail(to: \"a@example.com\")\nend\n", "app/views/helper_mailer/note.text.erb" => "<%= read_helper.inspect %>\n" },
  "mailer" => { "app/mailers/mailer_mailer.rb" => "class MailerMailer < ActionMailer::Base\n  include MailerReads\n  skip_before_action :set_mailer\n\n  def note = mail(to: \"a@example.com\", body: read_mailer.inspect)\nend\n" },
  "prepared" => { "config/initializers/prepared.rb" => "Rails.application.config.to_prepare { PreparedsController.skip_before_action :set_prepared }\n" },
  "looped" => { "config/initializers/looped.rb" => "Rails.application.config.to_prepare { %w[LoopedsController].each { |name| name.constantize.skip_before_action(:set_looped) } }\n" },
  "callback" => { "app/controllers/callbacks_controller.rb" => CONTROLLER.("callback", after: "  skip_callback :process_action, :before, :set_callback\n") },
  "reset" => { "app/controllers/resets_controller.rb" => CONTROLLER.("reset", after: "  reset_callbacks :process_action\n") },
  "wrap" => { "app/controllers/wraps_controller.rb" => CONTROLLER.("wrap", first: "  around_action :wrap_it\n  before_action { head(:forbidden) if params[:halt] }\n").sub(/end\n\z/, "\n  private\n\n  def wrap_it\n    yield\n    logger.info(read_wrap)\n  end\nend\n") },
  "process" => { "app/controllers/processs_controller.rb" => CONTROLLER.("process").sub(/end\n\z/, "\n  private\n\n  def process_action(*)\n    logger.info(read_process)\n    super\n  end\nend\n") },
  "start" => { "app/controllers/starts_controller.rb" => CONTROLLER.("start").sub(/end\n\z/, "\n  def initialize\n    super\n    logger&.info(read_start)\n  end\nend\n") },
  "outside" => { "app/models/outside_note.rb" => "class OutsideNote\n  def text = OutsidesController.new.send(:read_outside)\nend\n" },
  "public" => { "app/controllers/publics_controller.rb" => CONTROLLER.("public").sub(/end\n\z/, "\n  def told = read_public\nend\n"), "app/models/public_note.rb" => "class PublicNote\n  def text = PublicsController.new.told\nend\n" },
  "own" => { "app/controllers/owns_controller.rb" => CONTROLLER.("own").sub(/end\n\z/, "\n  private\n\n  def set_own = nil\nend\n") },
  "lower" => { "app/controllers/small_lowers_controller.rb" => "class SmallLowersController < LowersController\n  private\n\n  def set_lower = nil\nend\n" },
  "removed" => { "app/controllers/removeds_controller.rb" => CONTROLLER.("removed", action: "(remove_instance_variable(:@removed) && render(plain: read_removed.inspect))") },
  "emptied" => { "app/controllers/emptieds_controller.rb" => CONTROLLER.("emptied", action: "(instance_variables.each { |name| instance_variable_set(name, nil) if name == :@emptied } && render(plain: read_emptied.inspect))") },
  "some" => { "app/controllers/concerns/some_reads.rb" => CONCERN.("some", included: "before_action :set_some, only: :edit") },
  "ahead" => { "app/controllers/aheads_controller.rb" => CONTROLLER.("ahead", after: "  prepend_before_action :read_ahead\n") },
  "unnamed" => { "app/models/unnamed_note.rb" => "class UnnamedNote\n  def kind = Class.new(UnnamedsController) { skip_before_action :set_unnamed }\nend\n" },
  "limited" => { "app/controllers/limiteds_controller.rb" => CONTROLLER.("limited", first: "  rate_limit to: 1, within: 1, by: -> { read_limited.to_s }, store: ActiveSupport::Cache::MemoryStore.new\n") },
  "options" => { "app/controllers/optionss_controller.rb" => CONTROLLER.("options", first: "  before_action { url_for(action: :show) }\n").sub(/end\n\z/, "\n  def default_url_options = { a: read_options }\nend\n") },
  "optioned" => { "app/controllers/other_optioneds_controller.rb" => "class OtherOptionedsController < ActionController::Base\n  include OptionedReads\n  with_options(only: :show) { |some| some.skip_before_action :set_optioned }\n\n  def show = render(plain: read_optioned.inspect)\nend\n" },
  "sent" => { "app/controllers/other_sents_controller.rb" => "class OtherSentsController < ActionController::Base\n  include SentReads\n  send :skip_before_action, *action_names = %i[set_sent]\n\n  def show = render(plain: read_sent.inspect)\nend\n" },
  "extended" => { "app/controllers/concerns/skips.rb" => "module Skips\n  def without(*names) = skip_before_action(*names)\nend\n", "app/controllers/other_extendeds_controller.rb" => "class OtherExtendedsController < ActionController::Base\n  extend Skips\n  include ExtendedReads\n  without :set_extended\n\n  def show = render(plain: read_extended.inspect)\nend\n" },
  "block" => { "app/controllers/other_blocks_controller.rb" => "class OtherBlocksController < ActionController::Base\n  before_action { read_block }\n  include BlockReads\n\n  def show = head(:ok)\nend\n" },
  "halted" => { "app/controllers/halteds_controller.rb" => CONTROLLER.("halted", first: "  before_action { head(:forbidden) if params[:halt] }\n").sub(/end\n\z/, "\n  def process_action(*)\n    super\n  ensure\n    logger.info(read_halted)\n  end\nend\n") },
  "thrown" => { "app/controllers/concerns/thrown_reads.rb" => CONCERN.("thrown").sub("    @thrown = \"x\"\n", "    return if params[:none]\n\n    @thrown = \"x\"\n") }
}.freeze
ONLY = ENV["ONLY"]&.split(",")
PICKED = FORMS.select { |word, _| ONLY.nil? || ONLY.include?(word) }.freeze
FILES = PICKED.each_with_object({}) do |(word, more), files|
  files["app/controllers/#{word}s_controller.rb"] = CONTROLLER.(word)
  files["app/controllers/concerns/#{word}_reads.rb"] = CONCERN.(word)
  files.merge!(more)
end.freeze
ROUTES = FILES.keys.filter_map { |path| path[%r{controllers/(\w+)_controller\.rb}, 1] }.freeze
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => FILES.merge("config/routes.rb" => "Rails.application.routes.draw do\n#{ROUTES.map { "  get \"/#{_1}\", to: \"#{_1}#show\"\n" }.join}end\n"),
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = PICKED.keys.map { |word| [word, nil, %w[right nested].include?(word) ? "\"x\"" : "nil", "#{word.capitalize}Reads#read_#{word}"] }.freeze

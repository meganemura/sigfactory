# params[:id] in a controller where a filter's default value writes the
# key, or reads it in an action whose route has no :id. A filter is called
# with no argument, so each default runs. The last two give the writer or
# the params themselves another name.
# The values are what Action Pack 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/routes.rb" => <<~RUBY,
      Rails.application.routes.draw do
        resources :keywords, :positionals, :renamed_writes, :renamed_reads, only: :show
        resources :indirects, only: [:index, :show]
      end
    RUBY
    "app/controllers/keywords_controller.rb" => "class KeywordsController < ActionController::Base\n  before_action :prepare\n  def show = @seen = read_id\n  private\n  def prepare(x: (params[:id] = 1)); end\n  private\n  def read_id = params[:id]\nend\n",
    "app/controllers/positionals_controller.rb" => "class PositionalsController < ActionController::Base\n  before_action :prepare\n  def show = @seen = read_id\n  private\n  def prepare(x = (params[:id] = 1)); end\n  private\n  def read_id = params[:id]\nend\n",
    "app/controllers/indirects_controller.rb" => "class IndirectsController < ActionController::Base\n  before_action :prepare\n  def index = nil\n  def show = read_key\n  private\n  def prepare(x = read_key); end\n  def read_key = params[:id]\nend\n",
    "app/controllers/renamed_writes_controller.rb" => "class RenamedWritesController < ActionController::Base\n  alias_method :give, :params=\n  before_action { give(id: 1) }\n  def show = @seen = read_id\n  private\n  def read_id = params[:id]\nend\n",
    "app/controllers/renamed_reads_controller.rb" => "class RenamedReadsController < ActionController::Base\n  alias given params\n  before_action { given[:id] = 1 }\n  def show = @seen = read_id\n  private\n  def read_id = params[:id]\nend\n"
  },
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ]
}.freeze
CASES = [
  ["a keyword's default writes the key", nil, "1", "KeywordsController#read_id"],
  ["a positional default writes the key", nil, "1", "PositionalsController#read_id"],
  ["a default reads the key on a route without it", nil, "nil", "IndirectsController#read_key"],
  ["an alias of params= writes the key", nil, "1", "RenamedWritesController#read_id"],
  ["an alias of params writes the key", nil, "1", "RenamedReadsController#read_id"]
].freeze

# Two readers that stay untyped until a rule sees every way to break them:
# the record of an error that the app's own code makes with none, also
# through a method of its own whose name is one that a library gives a
# meaning, and flash.now where the app replaces what makes its value. Each
# value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/refusal_probe.rb" => "class RefusalProbe\n  def run\n    raise ActiveRecord::RecordInvalid\n  rescue ActiveRecord::RecordInvalid => error\n    error.record\n  end\nend\n",
    "app/models/ask_probe.rb" => "class AskProbe\n  def retry_on(error) = raise(error)\n\n  def read(fail_now)\n    retry_on(ActiveRecord::RecordInvalid) if fail_now\n    Order.new\n  rescue ActiveRecord::RecordInvalid => e\n    e.record\n  end\nend\n",
    "app/models/flash_probe.rb" => "class FlashProbe\n  def now = ActionDispatch::Flash::FlashHash.new.now\nend\n",
    "config/initializers/now.rb" => "require \"action_dispatch/middleware/flash\"\n\nclass ActionDispatch::Flash::FlashNow\n  def self.new(*) = 7\nend\n"
  }
}.freeze
CASES = [
  ["the record of an error made with none", nil, "nil", "RefusalProbe#run"],
  ["the record of an error a method of the app raises", nil, "nil", "AskProbe#read"],
  ["flash.now where its class has another new", nil, "7", "FlashProbe#now"]
].freeze

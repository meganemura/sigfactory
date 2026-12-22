# The record of an error that the app makes with none. The value is what
# Active Record 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/refusal_probe.rb" => "class RefusalProbe\n  def run\n    raise ActiveRecord::RecordInvalid\n  rescue ActiveRecord::RecordInvalid => error\n    error.record\n  end\nend\n"
  }
}.freeze
CASES = [
  ["the record of an error made with none", nil, "nil", "RefusalProbe#run"]
].freeze

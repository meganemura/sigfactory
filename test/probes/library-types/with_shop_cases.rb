# The zone while Object#with holds another value in its writer. Each value
# is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/temp_zone.rb" => "class TempZone\n  def zone = Time.zone\n\n  def current = Time.current\n\n  def held = Time.with(zone_default: nil) { [zone, current] }\nend\n"
  }
}.freeze
CASES = [
  ["Time.zone under with", nil, "nil", "TempZone#zone"],
  ["Time.current under with", nil, "Instance[%w[Time Object]]", "TempZone#current"]
].freeze

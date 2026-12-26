# A booted app: a computed send in a superclass, or in a block that runs on
# the instance, calls a private method the checker does not see it call.
# [name, nil, run-time value, target]
C = "  def show = loud(\"a\")\n  def title = @title\n  private def loud(text) = @title = text\nend\n"
SHOP = { "write" => {
  "app/models/s0.rb" => "class S0\n#{C}",
  "app/models/b1.rb" => "class B1\n  def run(n, v) = send(n, v)\nend\n",
  "app/models/s1.rb" => "class S1 < B1\n#{C.gsub("loud", "loud1")}",
  "app/models/s3.rb" => "class S3\n#{C.gsub("loud", "loud3")}",
  "app/models/o3.rb" => "class O3\n  def go(c, n) = c.instance_eval { send(n, 5) }\nend\n",
  "app/models/s4.rb" => "class S4\n#{C.gsub("loud", "loud4")}",
  "app/models/o4.rb" => "class O4\n  def go(c) = c.instance_eval(\"loud4(5)\")\nend\n"
} }.freeze
CASES = [
  ["PM0 control", nil, "\"a\"", "S0#title"],
  ["PM1 superclass send", nil, "5", "S1#title"],
  ["PM2 send in a block", nil, "5", "S3#title"],
  ["PM3 a string run as code", nil, "5", "S4#title"],
].freeze

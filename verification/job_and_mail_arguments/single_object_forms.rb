# A def on one object, written as `class << job` and as `def job.x`, and a schema. Run in an empty folder, as forms.rb.
require_relative "shop"
run = "job.perform_now"
{ "super" => ["def %sperform(size) = super(\"wide\")", run], "calls" => ["def %sgo = perform(\"wide\")", "job.go"], "written" => ["def %sgo = @arguments = [\"wide\"]", "job.go\n    #{run}"],
  "list" => ["def %sgo = arguments.replace([\"wide\"])", "job.go\n    #{run}"], "plain" => ["def %sweigh = 1", run] }.each do |name, (text, after)|
  job("opened_#{name}", wide: "job = PackJob.new(1)\n    class << job\n      #{format(text, "")}\n    end\n    #{after}")
  job("on_#{name}", wide: "job = PackJob.new(1)\n    #{format(text, "job.")}\n    #{after}")
end
job("opened_class", wide: "kind = KeepJob.const_get(:PackJob)\n    class << kind\n      def widen = perform_later(\"wide\")\n    end\n    kind.widen\n    #{LOW}")
job("schema_arguments", wide: "ActiveRecord::Base.connection\n    $wide = true\n    #{LOW}load Rails.root.join(\"db/pack_schema.rb\").to_s",
  files: { "db/pack_schema.rb" => "ActiveRecord::Schema[8.1].define(info: PackJob.perform_later(\"wide\") && {}) do\nend\n" })

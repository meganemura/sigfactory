# frozen_string_literal: true

require "json"
require "open3"
require "tmpdir"

# Resolve the output before scarp changes into the checked project. Only
# publish a document for subsequent runs once this run can read it.
module SavedCalls
  def self.read(app, output)
    saved = File.expand_path("calls.json", output)
    return JSON.parse(File.read(saved, encoding: "UTF-8")) if File.file?(saved)

    Dir.mktmpdir("scarp-", File.dirname(saved)) do |dir|
      pending = File.join(dir, "calls.json")
      command = yield
      out, status = Open3.capture2e(*command, "check", "--format=json", "--calls", "--output=#{pending}", chdir: app)
      unless [0, 1].include?(status.exitstatus) && File.file?(pending)
        abort "scarp check failed in #{app}:\n#{out.lines.last(10).join}"
      end

      document = JSON.parse(File.read(pending, encoding: "UTF-8"))
      File.rename(pending, saved)
      document
    end
  end
end

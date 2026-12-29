# frozen_string_literal: true

# Only aggregates go to stdout.
require_relative "measure"
ARGV.each do |root|
  glob = if File.directory?("#{root}/app")
           root.include?("shop") ? "{app,lib,config,db,test}" : "app"
         else
           "lib"
         end
  files = Dir["#{root}/#{glob}/**/*.rb"].reject { _1.include?("/vendor/") }.sort
  raise "Empty input" if files.empty?
  text = files.map { File.read(_1, encoding: "UTF-8") }.join("\n")
  library = Library.for(root)
  predictions = Hash.new { |h, k| h[k] = {} }
  [false, true].each do |rich|
    flow = Flow.new.prepare(text, rich)
    if (dir = ENV["PRIVATE"])
      File.write(File.join(dir, File.basename(root) + ".#{rich}.read"), JSON.generate(flow.read.to_a & flow.slots.values.flatten), perm: 0600)
    end
    [nil, library].each do |lib|
      puts JSON.generate([root, rich, !!lib, flow.solve(lib).summary])
      cell = (rich ? 2 : 0) + (lib ? 1 : 0)
      flow.slots.values.flatten.each do |id|
        predictions[id][cell] = flow.answers[id].to_a.sort if flow.answers[id]
      end
    end
  end
  if (dir = ENV["PRIVATE"])
    raise "Invalid private directory" unless File.directory?(dir)
    File.write(File.join(dir, File.basename(root) + ".json"), JSON.generate(predictions), perm: 0600)
  end
end

# frozen_string_literal: true

# What Ruby gives for each form of shop_cases.rb: the files in a folder of their own, loaded by
# Zeitwerk as a booted app does, one process a form. A form whose value is a String shows nothing.
# From the root of a Rails app: bin/rails runner run_forms.rb
require "tmpdir"
load File.join(__dir__, "shop_cases.rb")

KEPT.each do |word, (name, files, run)|
  Dir.mktmpdir do |root|
    files.call(word, word.capitalize).each do |path, text|
      FileUtils.mkdir_p(File.dirname(File.join(root, path)))
      File.write(File.join(root, path), text)
    end
    pid = fork do
      Rails.singleton_class.define_method(:root) { Pathname(root) }
      loader = Zeitwerk::Loader.new
      %w[app/models app/models/concerns app/services].each { loader.push_dir(File.join(root, _1)) if Dir.exist?(File.join(root, _1)) }
      loader.setup
      loader.eager_load
      puts "#{word} #{eval(run.call(word, word.capitalize)).inspect[0, 40]}  #{name}"
    rescue StandardError, ScriptError => e
      puts "#{word} RAISED #{e.message[0, 90]}  #{name}"
    ensure
      $stdout.flush
      exit!(0)
    end
    Process.wait(pid)
  end
end

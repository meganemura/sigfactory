# frozen_string_literal: true

# What Ruby gives for each form of shop_cases.rb, each in a process of its own.
# From the root of a Rails app with a Coupon: bin/rails runner run_forms.rb
require "tmpdir"
load File.join(__dir__, "shop_cases.rb")

KEPT.each do |word, (name, *)|
  c = word.capitalize
  Dir.mktmpdir do |root|
    FILES.select { |path, _| path.include?(word) }.each do |path, text|
      FileUtils.mkdir_p(File.dirname(File.join(root, path)))
      File.write(File.join(root, path), text)
    end
    pid = fork do
      loader = Zeitwerk::Loader.new
      %w[app/models app/models/concerns].each { loader.push_dir(File.join(root, _1)) }
      loader.setup
      loader.eager_load
      script = File.join(root, "script/#{word}.rb")
      load script if File.exist?(script)
      made = File.exist?(script) ? NoteCard : Object.const_get("#{c}Card")
      object = made.new
      object.public_send(:"#{word}_mark") if File.exist?(script)
      puts "#{word} #{object.public_send(:"#{word}_read").inspect}  #{name}"
    rescue StandardError, ScriptError => e
      puts "#{word} RAISED #{e.message[0, 90]}  #{name}"
    ensure
      $stdout.flush
      exit!(0)
    end
    Process.wait(pid)
  end
end

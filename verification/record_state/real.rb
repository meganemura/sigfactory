load File.join(__dir__, "forms.rb")
FORMS.each do |name, (files, _, run)|
  pid = fork do
    own = files.except("Gemfile").reject { |path, _| path.include?("overrides") }.sort_by { |path, _| [path.start_with?("config") ? 0 : 1, path.include?("low") || path.include?("maker") ? 1 : 0] }
    gave = begin
      own.each { |path, text| eval(text, TOPLEVEL_BINDING, path) }
      eval(run).inspect[0, 80]
    rescue Exception => e
      "raised #{e.class} #{e.message[0, 90]}"
    end
    $stdout.puts "real #{name}: #{gave}"; $stdout.flush; exit!
  end
  Process.wait(pid)
end

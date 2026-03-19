require "time"

buffer = []
puts "Memory Hog Fixture"
puts "project=dev-monitor-memory-hog"
puts "started=#{Time.now.utc.iso8601}"

loop do
  buffer << ("x" * 1024 * 1024)
  sleep 1
end

# frozen_string_literal: true

require_relative "test_helper"
require "textflow/speech"

module TextFlow
  class SpeechTest < Minitest::Test
    def test_write_wav_wraps_raw_pcm
      Dir.mktmpdir do |dir|
        raw_path = File.join(dir, "sample.raw")
        wav_path = File.join(dir, "sample.wav")
        File.binwrite(raw_path, [0, 1000, -1000, 0].pack("s<*"))

        speech = Speech.allocate
        speech.send(:write_wav, raw_path, wav_path)

        data = File.binread(wav_path)
        assert_equal "RIFF", data[0, 4]
        assert_equal "WAVE", data[8, 4]
        assert_equal "fmt ", data[12, 4]
        assert_equal "data", data[36, 4]
        assert_equal 8, data[40, 4].unpack1("V")
        assert_equal File.binread(raw_path), data[44..]
      end
    end

    def test_raw_peak_sample_reads_signed_pcm
      Dir.mktmpdir do |dir|
        raw_path = File.join(dir, "sample.raw")
        File.binwrite(raw_path, [0, -42, 1200, -300].pack("s<*"))

        speech = Speech.allocate

        assert_equal 1200, speech.send(:raw_peak_sample, raw_path)
      end
    end
  end
end

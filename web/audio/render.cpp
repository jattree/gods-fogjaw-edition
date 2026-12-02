// The worker gives each call a private /input and reads /output when it succeeds.
// The game-specific loop cuts and levelling stay in the release's Python builders.
#include <algorithm>
#include <array>
#include <cstdio>
#include <cstdint>
#include <type_traits>
#include <memory>
#include <vector>
#include <emscripten.h>
#include <gme/gme.h>
#define MT32EMU_API_TYPE 1
#include <mt32emu/mt32emu.h>
extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/opt.h>
#include <libswresample/swresample.h>
}

using File = std::unique_ptr<FILE, decltype(&fclose)>;

extern "C" EMSCRIPTEN_KEEPALIVE const char *render_spc(int seconds) {
    Music_Emu *raw = nullptr;
    auto err = gme_open_file("/input", &raw, 32000);
    if (err) return err;
    std::unique_ptr<Music_Emu, decltype(&gme_delete)> emu(raw, gme_delete);
    gme_ignore_silence(raw, 1);
    gme_set_autoload_playback_limit(raw, 0);
    if ((err = gme_start_track(raw, 0))) return err;
    File out(fopen("/output", "wb"), fclose);
    if (!out) return "Cannot open the SPC render";
    std::vector<short> block(64000);
    for (int i = 0; i < seconds; ++i) {
        if ((err = gme_play(raw, block.size(), block.data()))) return err;
        if (fwrite(block.data(), sizeof(short), block.size(), out.get()) != block.size())
            return "Cannot write the SPC render";
    }
    return nullptr;
}

// Same mono f32 conversion as the desktop ffmpeg invocation. Flush delayed samples at EOF.
struct Mono {
    SwrContext *swr = nullptr;
    File out{fopen("/output", "wb"), fclose};
    ~Mono() { swr_free(&swr); }
    bool open(const AVChannelLayout &channels, AVSampleFormat format, int rate, int target, bool soxr) {
        const AVChannelLayout mono = AV_CHANNEL_LAYOUT_MONO;
        return out && swr_alloc_set_opts2(&swr, &mono, AV_SAMPLE_FMT_FLT, target,
                                           &channels, format, rate, 0, nullptr) >= 0 &&
               (!soxr || av_opt_set(swr, "resampler", "soxr", 0) >= 0) && swr_init(swr) >= 0;
    }
    bool push(const uint8_t *const *data, int samples) {
        std::array<float, 8192> buffer;
        auto dst = reinterpret_cast<uint8_t *>(buffer.data());
        int n;
        do {
            n = swr_convert(swr, &dst, buffer.size(), data, samples);
            if (n < 0 || fwrite(buffer.data(), sizeof(float), n, out.get()) != unsigned(n)) return false;
            // A non-null input submits all its samples. Remaining output is buffered until the next call.
        } while (!data && n > 0);
        return true;
    }
};

struct Decoder {
    AVFormatContext *input = nullptr;
    AVCodecContext *codec = nullptr;
    AVFrame *frame = av_frame_alloc();
    AVPacket *packet = av_packet_alloc();
    ~Decoder() {
        av_packet_free(&packet);
        av_frame_free(&frame);
        avcodec_free_context(&codec);
        avformat_close_input(&input);
    }
};

extern "C" EMSCRIPTEN_KEEPALIVE const char *decode_flac(int target) {
    Decoder d;
    if (avformat_open_input(&d.input, "/input", av_find_input_format("flac"), nullptr) < 0 ||
        avformat_find_stream_info(d.input, nullptr) < 0) return "Cannot read the FLAC stream";
    const AVCodec *decoder = nullptr;
    int stream = av_find_best_stream(d.input, AVMEDIA_TYPE_AUDIO, -1, -1, &decoder, 0);
    if (stream < 0) return "No audio track in the FLAC file";
    d.codec = avcodec_alloc_context3(decoder);
    if (!d.codec || avcodec_parameters_to_context(d.codec, d.input->streams[stream]->codecpar) < 0 ||
        avcodec_open2(d.codec, decoder, nullptr) < 0) return "Cannot open the FLAC decoder";
    Mono mono;
    if (!mono.open(d.codec->ch_layout, d.codec->sample_fmt, d.codec->sample_rate, target, false))
        return "Cannot initialise the FLAC resampler";
    for (;;) {
        int rc = av_read_frame(d.input, d.packet);
        bool end = rc == AVERROR_EOF;
        if (!end && rc < 0) return "Error reading FLAC frames";
        if (end || d.packet->stream_index == stream) {
            if (avcodec_send_packet(d.codec, end ? nullptr : d.packet) < 0) return "Error decoding FLAC packet";
            while ((rc = avcodec_receive_frame(d.codec, d.frame)) >= 0) {
                if (!mono.push(d.frame->extended_data, d.frame->nb_samples)) return "Error resampling FLAC audio";
            }
            if (rc != AVERROR(EAGAIN) && rc != AVERROR_EOF) return "Incomplete FLAC frame";
        }
        av_packet_unref(d.packet);
        if (end) break;
    }
    return mono.push(nullptr, 0) ? nullptr : "Cannot finish FLAC audio";
}

// Munt uses rand() to vary pitch timer intervals. Each desktop smf2wav invocation starts
// glibc's default additive generator at seed 1. Keep the same timing on every browser build.
static std::array<uint32_t, 31> pitchState;
static size_t front, rear;
extern "C" int __wrap_rand() {
    uint32_t sum = pitchState[front] += pitchState[rear];
    front = (front + 1) % pitchState.size();
    rear = (rear + 1) % pitchState.size();
    return int(sum >> 1);
}

static void resetPitchTimer() {
    pitchState[0] = 1;
    for (size_t i = 1; i < pitchState.size(); ++i)
        pitchState[i] = uint64_t(pitchState[i - 1]) * 16807 % 2147483647;
    front = 3;
    rear = 0;
    for (size_t i = 0; i < 10 * pitchState.size(); ++i) __wrap_rand();
}

extern "C" EMSCRIPTEN_KEEPALIVE const char *render_roland() {
    resetPitchTimer();
    auto ctx = mt32emu_create_context({}, nullptr);
    std::unique_ptr<std::remove_pointer_t<decltype(ctx)>, decltype(&mt32emu_free_context)> synth(ctx, mt32emu_free_context);
    if (!ctx || mt32emu_add_rom_file(ctx, "/control") < 0 ||
        mt32emu_merge_and_add_rom_files(ctx, "/pcm_l", "/pcm_h") < 0) return "Cannot load the CM-32L ROMs";
    mt32emu_set_analog_output_mode(ctx, MT32EMU_AOM_DIGITAL_ONLY);
    mt32emu_select_renderer_type(ctx, MT32EMU_RT_BIT16S);
    if (mt32emu_open_synth(ctx) < 0) return "Cannot start the CM-32L";
    mt32emu_set_dac_input_mode(ctx, MT32EMU_DAC_NICE);

    File events(fopen("/input", "rb"), fclose);
    Mono mono;
    const AVChannelLayout stereo = AV_CHANNEL_LAYOUT_STEREO;
    if (!events || !mono.open(stereo, AV_SAMPLE_FMT_S16, 32000, 15625, true))
        return "Cannot initialise the Roland renderer";
    int rendered = 0, skipped = 0;
    bool playing = false;
    auto playUntil = [&](int end) {
        int left = std::max(1, end - rendered);  // smf2wav advances even for simultaneous events
        while (left > 0) {
            std::array<int16_t, 8192> samples;
            int n = std::min(left, 4096);
            mt32emu_render_bit16s(ctx, samples.data(), n);
            int start = 0;
            if (!playing) {
                while (start < n && !samples[2 * start] && !samples[2 * start + 1]) ++start;
                skipped += start;
                playing = start < n;
            }
            auto src = reinterpret_cast<const uint8_t *>(samples.data() + 2 * start);
            if (start < n && !mono.push(&src, n - start)) return false;
            rendered += n;
            left -= n;
        }
        return true;
    };
    uint32_t event[2];  // sample position, followed by the length and bytes of the MIDI message
    std::vector<uint8_t> msg;
    while (fread(event, sizeof(event), 1, events.get()) == 1) {
        msg.resize(event[1]);
        if (fread(msg.data(), 1, msg.size(), events.get()) != msg.size() || !playUntil(event[0]))
            return "Incomplete Roland event stream";
        if (msg.empty()) continue;  // timed SMF metadata
        if (msg[0] == 0xf0) mt32emu_play_sysex(ctx, msg.data(), msg.size());
        else {
            uint32_t packed = 0;
            for (size_t i = 0; i < msg.size() && i < 3; ++i) packed |= uint32_t(msg[i]) << (8 * i);
            mt32emu_play_msg(ctx, packed);
        }
    }
    for (int channel = 0; channel < 16; ++channel) {
        mt32emu_play_msg(ctx, 0x0040b0 | channel);
        mt32emu_play_msg(ctx, 0x007bb0 | channel);
    }
    // Only the first two passes enter the cut. Include the start trim and the resampler's filter tail.
    return playUntil(rendered + skipped + 32000) && mono.push(nullptr, 0) ? nullptr : "Cannot finish Roland audio";
}

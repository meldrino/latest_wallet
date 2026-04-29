#include <stdint.h>
#include <string.h>
#include <atomic>
#include <thread>
#include <vector>

// --- Optimized Blake2b (PoW) ---
typedef uint64_t u64;
static const u64 blake2b_iv[8] = { 0x6a09e667f3bcc908ULL, 0xbb67ae8584caa73bULL, 0x3c6ef372fe94f82bULL, 0xa54ff53a5f1d36f1ULL, 0x510e527fad682d1aULL, 0x9b05688c2b3e6c1fULL, 0x1f83d9abfb41bd6bULL, 0x5be0cd19137e2179ULL };
static const uint8_t blake2b_sigma[12][16] = { {0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15},{14,10,4,8,9,15,13,6,1,12,0,2,11,7,5,3},{11,8,12,0,5,2,15,13,10,14,3,6,7,1,9,4},{7,9,3,1,13,12,11,14,2,6,5,10,4,0,15,8},{9,0,5,7,2,4,10,15,14,1,11,12,6,8,3,13},{2,12,6,10,0,11,8,3,4,13,7,5,15,14,1,9},{12,5,1,15,14,13,4,10,0,7,6,3,9,2,8,11},{13,11,7,14,12,1,3,9,5,0,15,4,8,6,2,10},{6,15,14,9,11,3,0,8,12,2,13,7,1,4,10,5},{10,2,8,4,7,6,1,5,15,11,9,14,3,12,13,0},{0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15},{14,10,4,8,9,15,13,6,1,12,0,2,11,7,5,3} };
inline u64 rotr64(u64 x, int n) { return (x >> n) | (x << (64 - n)); }
#define G(r,i,a,b,c,d) do { a=a+b+m[blake2b_sigma[r][2*i]]; d=rotr64(d^a,32); c=c+d; b=rotr64(b^c,24); a=a+b+m[blake2b_sigma[r][2*i+1]]; d=rotr64(d^a,16); c=c+d; b=rotr64(b^c,63); } while(0)
#define ROUND(r) do { G(r,0,v[0],v[4],v[8],v[12]); G(r,1,v[1],v[5],v[9],v[13]); G(r,2,v[2],v[6],v[10],v[14]); G(r,3,v[3],v[7],v[11],v[15]); G(r,4,v[0],v[5],v[10],v[15]); G(r,5,v[1],v[6],v[11],v[12]); G(r,6,v[2],v[7],v[8],v[13]); G(r,7,v[3],v[4],v[9],v[14]); } while(0)

extern "C" {
    std::atomic<bool> found(false);
    std::atomic<u64> final_work(0);

    void solver_thread(const uint8_t* root, u64 threshold, u64 start_nonce, int step) {
        uint8_t work_bytes[8];
        u64 nonce = start_nonce;
        while (!found) {
            for (int i = 0; i < 8; i++) work_bytes[i] = (nonce >> (i * 8)) & 0xFF;
            u64 v[16], m[16];
            m[0] = 0x01010008ULL;
            for (int i = 1; i < 16; i++) m[i] = 0;
            for (int i = 0; i < 8; i++) v[i] = blake2b_iv[i];
            v[0] ^= m[0];
            memset(m, 0, sizeof(m));
            memcpy(m, work_bytes, 8);
            memcpy((uint8_t*)m + 8, root, 32);
            for (int i = 0; i < 8; i++) v[i + 8] = blake2b_iv[i];
            v[12] ^= 40; v[14] ^= ~0ULL;
            for (int r = 0; r < 10; r++) ROUND(r);
            if ((v[0] ^ v[8]) >= threshold) {
                final_work = nonce;
                found = true;
                return;
            }
            nonce += step;
        }
    }

    __attribute__((visibility("default"))) __attribute__((used))
    uint64_t solve_pow(const uint8_t* root, uint64_t threshold, int threads_count) {
        found = false;
        final_work = 0;
        std::vector<std::thread> threads;
        for (int i = 0; i < threads_count; i++) {
            threads.emplace_back(solver_thread, root, threshold, (u64)i, threads_count);
        }
        for (auto& t : threads) t.join();
        return final_work;
    }
}

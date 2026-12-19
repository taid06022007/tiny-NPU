# Tiny NPU - Bản Tích hợp SRAM Macro (Verilog & OpenRAM FreePDK45, INT8)

Thư mục này là phiên bản phát triển tiếp theo từ bản `tiny_npu_baseline`, tập trung vào việc chuẩn hóa mã nguồn phần cứng sang Verilog, tinh gọn lõi tính toán tập trung vào **INT8 (`mac_int8`)**, và thay thế bộ nhớ mô hình hành vi bằng các khối cứng **SRAM Macro** thực tế để hướng tới quy trình tổng hợp và thiết kế vật lý vi mạch (ASIC).

## 1. Thư viện công nghệ và Memory Compiler tạo SRAM Macro

Thiết kế sử dụng trình biên dịch bộ nhớ mã nguồn mở **OpenRAM** kết hợp với thư viện công nghệ **FreePDK45 (CMOS 45nm)** để sinh ra các khối SRAM Macro 2 cổng dạng `1RW + 1R` (Port 0 đọc/ghi, Port 1 chuyên đọc):

- **Khối nhớ chính `SRAM0` (16 KB - `16384 x 8-bit`):**
  - Được tạo bằng cách ghép nối theo **chiều sâu địa chỉ (4 Banks)** từ **4 khối Macro `dpram_1rw_1r_4096x8`** (mỗi khối có dung lượng `4096 x 8-bit` = 4 KB).
- **Khối nhớ cộng dồn `ACC SRAM` (1 KB - `256 x 32-bit`):**
  - Được tạo bằng cách ghép song song theo **chiều rộng dữ liệu (4 Slices)** từ **4 khối Macro `dpram_1rw_1r_256x8`** (mỗi khối phụ trách 8 bit, ghép lại thành từ nhớ 32-bit để lưu giá trị cộng dồn partial-sum của mảng tính toán).

*(Mô hình mô phỏng Verilog và đặc tả timing `.lib` của 2 khối Macro được đặt trong `sram_macros/`.)*

## 2. Viết lại lớp Wrapper bộ nhớ (`rtl/mem/sram_dp.v`)

Để tích hợp các khối cứng OpenRAM vào hệ thống mà không làm xáo trộn giao diện kết nối với khối điều khiển `gemm_ctrl`, module `sram_dp.v` đã được viết lại đóng vai trò làm **lớp Wrapper**:

- Chuyển đổi các tín hiệu cho phép đọc/ghi từ mức tích cực cao của logic điều khiển sang mức **tích cực thấp** (`csb0`, `web0`, `csb1`) đúng với chuẩn chân của OpenRAM Macro.
- Đối với `SRAM0` (ghép 4 bank `4096x8`), lớp Wrapper sử dụng 2 bit địa chỉ cao `addr[13:12]` để giải mã chọn đúng bank cần ghi/đọc, đồng thời dùng thanh ghi chốt chỉ số bank trễ 1 chu kỳ xung nhịp (`rd_bank_q`) để điều khiển bộ Mux đầu ra lấy đúng dữ liệu đọc về.
- Đối với `ACC SRAM` (ghép 4 khối `256x8`), lớp Wrapper chia đều bus dữ liệu 32-bit thành 4 lát 8-bit nối song song vào 4 Macro cùng chung địa chỉ `addr[7:0]`.
- Hỗ trợ cờ biên dịch `USE_SRAM_MACRO` để dễ dàng chuyển đổi qua lại giữa chạy mô phỏng với SRAM Macro thật và mô hình hành vi khi cần kiểm tra nhanh.

## 3. Tinh gọn lõi tính toán INT8 & chuẩn hóa Verilog-2001 (`.v`)

Toàn bộ mã nguồn từ ngôn ngữ SystemVerilog (`.sv` ở bản baseline) đã được chuyển sang **Verilog-2001** thuần và tinh gọn cho phần cứng ASIC:

- **Chỉ giữ lõi tính toán INT8 (`mac_int8.v`):** Lược bỏ toàn bộ nhánh FP16 (`mac_fp16.v`, `fp16_utils_pkg.vh` và các thanh ghi đệm/đường dữ liệu FP16 trong `pe.v`, `systolic_array.v`, `gemm_ctrl.v`, `gemm_top.v`). Mảng Systolic `16x16` gồm 256 PE thực hiện nhân tích lũy `INT8 × INT8 → INT32` (kèm bão hòa / requantize về INT8), giúp giảm mạnh diện tích, công suất và thời gian tổng hợp.
- Các package SystemVerilog được chuyển thành file header `.vh` trong `rtl/pkg/` (`npu_pkg.vh`, `isa_pkg.vh`, `npu_defs.vh`).
- Toàn bộ khối lõi tính toán (`mac_int8.v`, `pe.v`, `systolic_array.v`, `gemm_ctrl.v`) và khối đóng gói tổng `gemm_top.v` đều viết bằng Verilog chuẩn, tương thích tốt với trình mô phỏng **Cadence Xcelium** (`sim/run_xcelium_macro.sh`) và công cụ tổng hợp mạch ASIC 45nm **Cadence Genus** (`syn/run_syn.sh`).

## 4. Cấu trúc thư mục

- `rtl/pkg/`     : Các file header định nghĩa hằng số và hàm hỗ trợ (`.vh`).
- `rtl/mem/`     : Lớp Wrapper bộ nhớ `sram_dp.v` bọc các khối OpenRAM Macro.
- `rtl/gemm/`    : Lõi Systolic Array 16x16 INT8 (`mac_int8.v`, `pe.v`, `systolic_array.v`), bộ điều khiển `gemm_ctrl.v` và module tổng `gemm_top.v`.
- `sram_macros/` : Mô hình Verilog và thư viện `.lib` của 2 khối OpenRAM (`dpram_1rw_1r_4096x8` và `dpram_1rw_1r_256x8`).
- `python/` & `vectors/` : Bộ công cụ Python Golden Model và dữ liệu `.hex` kiểm chứng INT8.
- `sim/`         : Testbench `tb_gemm_sram.v`, `filelist_macro.f` và script chạy Xcelium với SRAM Macro.
- `syn/`         : Script tổng hợp mạch Cadence Genus (`run_syn.sh`, `scripts/run_genus.tcl`) và ràng buộc thời gian (`constraints/gemm_top.sdc`).

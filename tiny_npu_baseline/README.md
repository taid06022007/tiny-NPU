# Tiny NPU - Bản Baseline (SystemVerilog & Behavioral SRAM)

Thư mục này chứa phiên bản cơ sở (baseline) của khối tính toán nhân ma trận trong kiến trúc Tiny NPU, được trích xuất và tinh gọn từ dự án mã nguồn mở gốc:
- Nguồn tham khảo: https://github.com/harishsg993010/tiny-NPU

## 1. Những phần đã tách ra từ dự án gốc

Dự án gốc là một hệ thống NPU hoàn chỉnh gồm nhiều tầng phần cứng và phần mềm đi kèm. Để tập trung đi sâu vào thiết kế và kiểm chứng lõi tính toán chính trước khi đưa vào quy trình thiết kế vi mạch ASIC, phiên bản này đã được tách như sau:

- **Các khối giữ lại (Lõi GEMM và Bộ nhớ):**
  - Mảng tính toán tâm thu **16x16 Systolic Array** (`systolic_array.sv`, `pe.sv`) cùng các bộ nhân cộng hỗ trợ dữ liệu **INT8** và **FP16** (`mac_int8.sv`, `mac_fp16.sv`).
  - Bộ điều khiển trạng thái chia khối ma trận **Tiling Controller** (`gemm_ctrl.sv`) để xử lý được các ma trận có kích thước lớn hơn 16x16.
  - Khối bộ nhớ Dual-Port SRAM viết ở **mức hành vi (Behavioral RTL)** (`sram_dp.sv`), đóng vai trò làm bộ nhớ dữ liệu `SRAM0` và bộ nhớ lưu tổng tích lũy trung gian `ACC SRAM`.
  - Các package định nghĩa kiểu dữ liệu và hàm hỗ trợ (`npu_pkg.sv`, `isa_pkg.sv`, `fp16_utils_pkg.sv`).
- **Các phần đã lược bỏ:**
  - Lược bỏ các khối điều khiển hệ thống bên ngoài lõi nhân ma trận của repo gốc (như khối giao tiếp bus hệ thống/DMA, bộ giải mã tập lệnh toàn cục và các khối xử lý phụ trợ ngoài GEMM) để tạo thành một khối **Standalone GEMM + SRAM** gọn nhẹ, dễ mô phỏng và phân tích sóng.

## 2. Lớp Application và Kiểm chứng (Python Golden Model)

Ở dự án gốc, lớp Application đóng vai trò chạy mô hình ở mức cao và biên dịch tập lệnh điều khiển toàn bộ NPU. Khi tách riêng lõi GEMM ra hoạt động độc lập, lớp Application được tinh gọn lại trong thư mục `python/` để phục vụ trực tiếp cho việc kiểm chứng phần cứng:

- Sử dụng **Golden Model bằng Python** (`python/golden/gemm_ref.py` và `quant.py`) để tính toán chuẩn xác từng bit cho phép nhân ma trận INT8 và bước lượng tử hóa lại (`requantize`).
- Script `python/gen_test_vectors.py` tự động sinh dữ liệu kiểm thử dưới dạng file `.hex` (`mat_A.hex`, `mat_B.hex`, `mat_C_golden.hex`, `config.hex`) lưu vào thư mục `vectors/` với 3 kịch bản (ma trận nhỏ 4x4, ma trận kích thước lẻ có requantize, và ma trận lớn chạy nhiều tile).
- Testbench `sim/tb_gemm_sram.sv` nạp trực tiếp các file `.hex` này vào `SRAM0`, kích hoạt `gemm_ctrl` chạy tính toán trên Cadence Xcelium và tự động so sánh kết quả đầu ra với kết quả chuẩn của Python để báo `PASS/FAIL`.

## 3. Cấu trúc thư mục

- `rtl/pkg/` : Các package khai báo tham số và kiểu dữ liệu (`.sv`).
- `rtl/mem/` : Mô hình bộ nhớ SRAM 2 cổng mức hành vi (`sram_dp.sv`).
- `rtl/gemm/`: Lõi tính toán Systolic Array 16x16 và bộ điều khiển `gemm_ctrl.sv`.
- `python/`  : Lớp ứng dụng Python tính kết quả mẫu (Golden Model) và sinh test vector.
- `vectors/` : Bộ dữ liệu `.hex` đầu vào và kết quả mẫu cho các test case.
- `sim/`     : Testbench và script chạy mô phỏng RTL trên Cadence Xcelium (`run_xcelium.sh`).

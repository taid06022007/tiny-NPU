# Tiny NPU - Thiết kế và Tích hợp Khối Nhân Ma Trận (GEMM Engine)

Repository này lưu trữ quá trình nghiên cứu, thiết kế RTL và kiểm chứng phần cứng cho khối tính toán nhân ma trận (**16x16 Systolic Array GEMM Engine**) dựa trên kiến trúc Tiny NPU, hướng tới quy trình thiết kế vi mạch số (ASIC Design).

Dự án được chia thành 2 giai đoạn tương ứng với 2 thư mục chính trong repository:

## Cấu trúc Repository

### 1. [`tiny_npu_baseline/`](./tiny_npu_baseline) — Phiên bản Cơ sở (SystemVerilog & Behavioral SRAM)
- Tách riêng khối lõi tính toán nhân ma trận (GEMM 16x16, bộ điều khiển chia khối `gemm_ctrl`) và khối bộ nhớ khỏi dự án gốc [harishsg993010/tiny-NPU](https://github.com/harishsg993010/tiny-NPU).
- Sử dụng mô hình bộ nhớ SRAM viết ở mức hành vi (Behavioral RTL).
- Kết hợp lớp kiểm chứng bằng Python (Golden Model) để tự động sinh dữ liệu ma trận `.hex` và kiểm tra tính đúng đắn của thuật toán phần cứng trên trình mô phỏng Cadence Xcelium.

### 2. [`tiny_npu_sram_macro/`](./tiny_npu_sram_macro) — Phiên bản Tích hợp SRAM Macro (Verilog & OpenRAM 45nm)
- Chuyển đổi toàn bộ thiết kế từ SystemVerilog (`.sv`) sang chuẩn **Verilog-2001** (`.v`) để phục vụ tổng hợp mạch.
- Sử dụng Memory Compiler mã nguồn mở **OpenRAM** với thư viện công nghệ **FreePDK45 (45nm)** để tạo các khối cứng SRAM Macro cho `SRAM0` (4 khối `4096x8`) và `ACC SRAM` (4 khối `256x8`).
- Viết lại lớp Wrapper bộ nhớ (`sram_dp.v`) để ghép nối, giải mã chọn Bank và đồng bộ tín hiệu đọc/ghi giữa bộ điều khiển trung tâm với các khối SRAM Macro thực tế.

---
Chi tiết về kiến trúc, những phần đã chỉnh sửa và cấu trúc file của từng giai đoạn được trình bày cụ thể trong file `README.md` bên trong mỗi thư mục.

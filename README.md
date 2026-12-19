# Tiny NPU - Thiết kế và Tích hợp Khối Nhân Ma Trận (GEMM Engine)

Repository này lưu trữ quá trình nghiên cứu, thiết kế RTL và kiểm chứng phần cứng cho khối tính toán nhân ma trận (**16x16 Systolic Array GEMM Engine**) dựa trên kiến trúc Tiny NPU, hướng tới quy trình thiết kế vi mạch số (ASIC Design).

Dự án gồm 3 thư mục chính liên kết chặt chẽ với nhau theo đúng quy trình thiết kế vi mạch số (từ RTL → Tích hợp SRAM Macro → Tổng hợp & Gate-Level Simulation):

## Cấu trúc Repository

### 1. [`tiny_npu_baseline/`](./tiny_npu_baseline) — Phiên bản Cơ sở (SystemVerilog & Behavioral SRAM)
- Tách riêng khối lõi tính toán nhân ma trận (GEMM 16x16, bộ điều khiển chia khối `gemm_ctrl`) và khối bộ nhớ khỏi dự án gốc [harishsg993010/tiny-NPU](https://github.com/harishsg993010/tiny-NPU).
- Sử dụng mô hình bộ nhớ SRAM viết ở mức hành vi (Behavioral RTL).
- Kết hợp lớp kiểm chứng bằng Python (Golden Model) để tự động sinh dữ liệu ma trận `.hex` và kiểm tra tính đúng đắn của thuật toán phần cứng trên trình mô phỏng Cadence Xcelium.

### 2. [`tiny_npu_sram_macro/`](./tiny_npu_sram_macro) — Phiên bản Tích hợp SRAM Macro (Verilog & OpenRAM 45nm, INT8)
- Chuyển đổi toàn bộ thiết kế từ SystemVerilog (`.sv`) sang chuẩn **Verilog-2001** (`.v`) và tinh gọn lõi tính toán chỉ giữ **MAC INT8 (`INT8 × INT8 → INT32`)** để tối ưu diện tích, công suất và phục vụ tổng hợp mạch ASIC.
- Sử dụng Memory Compiler mã nguồn mở **OpenRAM** với thư viện công nghệ **FreePDK45 (45nm)** để tạo các khối cứng SRAM Macro cho `SRAM0` (4 khối `4096x8`) và `ACC SRAM` (4 khối `256x8`).
- Viết lại lớp Wrapper bộ nhớ (`sram_dp.v`) để ghép nối, giải mã chọn Bank và đồng bộ tín hiệu đọc/ghi giữa bộ điều khiển trung tâm với các khối SRAM Macro thực tế.
- Tích hợp sẵn luồng tổng hợp mạch phẳng (Flat Synthesis) trên **Cadence Genus** (`syn/`).

### 3. [`ProcessDesignKit/`](./ProcessDesignKit) — Thư viện Công nghệ (FreePDK45 45nm & SkyWater SKY130 130nm)
- **`freepdk-45nm/`** *(thư viện chính dùng cho `tiny_npu_sram_macro` để khớp với OpenRAM 45nm SRAM Macro)*:
  - **Nguồn gốc:** Lấy và tinh gọn từ bộ thư viện mã nguồn mở [mflowgen/freepdk-45nm](https://github.com/mflowgen/freepdk-45nm) (FreePDK45 + NanGate Open Cell Library 45nm), chỉ giữ lại đúng các file cần thiết cho luồng **RTL → Tổng hợp (Synthesis) → Mô phỏng mức cổng (Gate-Level Simulation)**.
  - **Các file chính:** `.lib` (`stdcells.lib`, `stdcells-wc.lib`, `stdcells-bc.lib`) mô tả timing/power ở 3 góc hoạt động (Typical / Slow / Fast) cho Synthesis (Cadence Genus, Yosys), đi liền với `.v` (`stdcells.v`) cho Gate-Level Simulation (Cadence Xcelium, ModelSim/QuestaSim, Icarus Verilog, Vivado `xsim`).
- **`pdk_sky130nm/`** *(đính kèm riêng cho cộng đồng GitHub muốn tổng hợp / mô phỏng mức cổng trên tiến trình mở SkyWater SKY130 130nm)*:
  - Gồm 3 file cốt lõi cho họ cell mật độ cao `sky130_fd_sc_hd`: `sky130_fd_sc_hd__tt_025C_1v80.lib` (Liberty Typical corner, 1.80V, 25°C), `sky130_fd_sc_hd.v` (mô hình Verilog cho GLS) và `primitives.v` (các UDP/primitive nền bắt buộc nạp cùng khi chạy GLS).

---
Chi tiết về kiến trúc, những phần đã chỉnh sửa và cấu trúc file của từng giai đoạn được trình bày cụ thể trong file `README.md` bên trong mỗi thư mục.

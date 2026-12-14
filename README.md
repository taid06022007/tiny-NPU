# Tiny NPU - Thiết kế và Tích hợp Khối Nhân Ma Trận (GEMM Engine)

Repository này lưu trữ quá trình nghiên cứu, thiết kế RTL và kiểm chứng phần cứng cho khối tính toán nhân ma trận (**16x16 Systolic Array GEMM Engine**) dựa trên kiến trúc Tiny NPU, hướng tới quy trình thiết kế vi mạch số (ASIC Design).

Dự án gồm 3 thư mục chính liên kết chặt chẽ với nhau theo đúng quy trình thiết kế vi mạch số (từ RTL → Tích hợp SRAM Macro → Tổng hợp & Gate-Level Simulation):

## Cấu trúc Repository

### 1. [`tiny_npu_baseline/`](./tiny_npu_baseline) — Phiên bản Cơ sở (SystemVerilog & Behavioral SRAM)
- Tách riêng khối lõi tính toán nhân ma trận (GEMM 16x16, bộ điều khiển chia khối `gemm_ctrl`) và khối bộ nhớ khỏi dự án gốc [harishsg993010/tiny-NPU](https://github.com/harishsg993010/tiny-NPU).
- Sử dụng mô hình bộ nhớ SRAM viết ở mức hành vi (Behavioral RTL).
- Kết hợp lớp kiểm chứng bằng Python (Golden Model) để tự động sinh dữ liệu ma trận `.hex` và kiểm tra tính đúng đắn của thuật toán phần cứng trên trình mô phỏng Cadence Xcelium.

### 2. [`tiny_npu_sram_macro/`](./tiny_npu_sram_macro) — Phiên bản Tích hợp SRAM Macro (Verilog & OpenRAM 45nm)
- Chuyển đổi toàn bộ thiết kế từ SystemVerilog (`.sv`) sang chuẩn **Verilog-2001** (`.v`) để phục vụ tổng hợp mạch.
- Sử dụng Memory Compiler mã nguồn mở **OpenRAM** với thư viện công nghệ **FreePDK45 (45nm)** để tạo các khối cứng SRAM Macro cho `SRAM0` (4 khối `4096x8`) và `ACC SRAM` (4 khối `256x8`).
- Viết lại lớp Wrapper bộ nhớ (`sram_dp.v`) để ghép nối, giải mã chọn Bank và đồng bộ tín hiệu đọc/ghi giữa bộ điều khiển trung tâm với các khối SRAM Macro thực tế.

### 3. [`ProcessDesignKit/`](./ProcessDesignKit) — Thư viện Công nghệ FreePDK45 (CMOS 45nm)
- **Nguồn gốc:** Lấy và tinh gọn từ bộ thư viện mã nguồn mở [mflowgen/freepdk-45nm](https://github.com/mflowgen/freepdk-45nm) (FreePDK45 + NanGate Open Cell Library 45nm), chỉ giữ lại các file phục vụ flow thiết kế số.
- **Mục đích sử dụng:** Cung cấp thư viện Standard Cell 45nm để tổng hợp mã RTL (`tiny_npu_sram_macro`) ra Gate-Level Netlist, chạy mô phỏng mức cổng (**Gate-Level Simulation**) và phục vụ bước thiết kế vật lý (P&R).
- **Các đuôi file chính (liên quan mật thiết với nhau):**
  - **`.lib`** (`stdcells.lib`, `-wc.lib`, `-bc.lib`): Mô tả đặc tính thời gian (delay) và công suất của từng cổng logic — dùng cho bước **Tổng hợp mạch (Synthesis)** và kiểm tra timing.
  - **`.v`** (`stdcells.v`): Mô hình Verilog mô tả hoạt động logic và delay của chính các cổng đó — dùng cho bước **Gate-Level Simulation** (chạy được trên Cadence Xcelium, ModelSim/QuestaSim, Icarus Verilog, Vivado `xsim`).
  - **`.lef`** (`rtk-tech.lef`, `stdcells.lef`): Mô tả hình học vật lý (kích thước cell, lớp kim loại đi dây, vị trí chân) — dùng cho bước **Place & Route (P&R)**.
  - *(Ba loại file `.lib`, `.v`, `.lef` luôn đi liền với nhau vì cùng mô tả một tập Standard Cell duy nhất dưới 3 góc nhìn: Timing – Mô phỏng – Vật lý; tên cell và tên chân phải khớp tuyệt đối giữa cả 3 file thì luồng từ Tổng hợp → Gate-Level Simulation → P&R mới thông suốt.)*
  - Ngoài ra còn có `.tcl` (cấu hình tự động), `.captable` (điện dung ký sinh), `.gds` / `.cdl` / `.rule` (phục vụ kiểm tra vật lý DRC/LVS sau P&R).

---
Chi tiết về kiến trúc, những phần đã chỉnh sửa và cấu trúc file của từng giai đoạn được trình bày cụ thể trong file `README.md` bên trong mỗi thư mục.

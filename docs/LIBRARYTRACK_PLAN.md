# LibraryTrack – Mobile Library Management and Monitoring System

**Course:** IS112 – Management Information Systems / ProfEle1 – Mobile Application Development  
**Proposed Organization:** Northlink Technological College (NTC) – Library Department  
**Platform:** Android (Responsive across Mobile, Tablet, and Desktop)  
**Architecture:** Serverless Client-Cloud (Flutter + Firebase)

---

## 1. Technology Stack (Locked)

| Component | Technology | Purpose |
| :--- | :--- | :--- |
| **Mobile Framework** | Flutter | Cross-platform UI (Android primary, responsive tablet/desktop) |
| **Programming Language** | Dart | Application logic, state management, models |
| **Backend Platform** | Firebase | Managed serverless backend |
| **Database** | Cloud Firestore | Real-time NoSQL document database for all library records |
| **Authentication** | Firebase Authentication | Email/password sign-in, session management, role-based access |
| **Push Notifications** | Firebase Cloud Messaging (FCM) | Due-date reminders and overdue alerts |
| **File Storage** | Firebase Storage | Book cover images and exported PDF reports |
| **Call Number & Scanner** | `mobile_scanner` + Call Number Generator | Generate scannable call-number labels and scan physical copies |
| **IDE & Tools** | VS Code / Android Studio / Figma | Development, emulator testing, UI/UX design |
| **Version Control** | GitHub | Source code management and team collaboration |

---

## 2. System Architecture

```text
Flutter Mobile Application (Student • Librarian • Library Manager)
   ├── Firebase Authentication (Login, Registration, Role Claims)
   ├── Cloud Firestore (Real-time Reads/Writes & Transactions)
   ├── Firebase Storage (Book Covers & Generated PDFs)
   └── Firebase Cloud Messaging (Due-Date & Overdue Push Alerts)
```

1. Users authenticate via **Firebase Authentication**; their role (`librarian`, `student`, `library_manager`) is stored in the `users/{uid}` Firestore document and enforced via Firestore Security Rules.
2. **Cloud Firestore** provides real-time synchronization so book availability updates immediately across all connected devices.
3. Borrowing and returning use **Firestore Transactions** to guarantee that a physical copy cannot be borrowed by two students simultaneously.
4. **Call Number & Mobile Scanner** generates unique call-number labels for physical copies and uses the device camera (`mobile_scanner`) for instant lookup during borrowing and returning.
5. **Firebase Cloud Messaging** delivers due-date reminders and overdue notifications to student devices.

---

## 3. Cloud Firestore Database Structure

| Collection | Purpose | Key Fields |
| :--- | :--- | :--- |
| `users` | Account profiles & roles | `uid`, `email`, `displayName`, `role` (`librarian` \| `student` \| `library_manager`), `isActive`, `createdAt` |
| `students` | Student academic records | `studentId`, `userId`, `fullName`, `program`, `yearLevel`, `maxBorrowLimit`, `activeBorrowCount` |
| `categories` | Book classifications | `name`, `description` |
| `books` | Book catalog metadata | `title`, `author`, `isbn`, `categoryId`, `coverUrl`, `totalCopies`, `availableCopies` |
| `book_copies` | Physical copies & call numbers | `bookId`, `callNumber`, `copyNumber`, `status` (`available` \| `borrowed` \| `damaged` \| `lost`), `condition` |
| `borrowings` | Borrowing transactions | `studentId`, `copyId`, `bookId`, `librarianId`, `borrowedAt`, `dueDate`, `status` (`active` \| `returned` \| `overdue`) |
| `returns` | Return records | `borrowingId`, `copyId`, `returnedAt`, `processedBy`, `daysOverdue`, `conditionOnReturn` |
| `notifications` | Notification history | `userId`, `title`, `body`, `type`, `isRead`, `sentAt` |
| `fines` | Optional overdue penalties | `borrowingId`, `studentId`, `amount`, `status` (`unpaid` \| `paid`) |
| `activity_logs` | Audit trail | `actorId`, `action`, `targetCollection`, `targetId`, `timestamp` |

### Core Data Integrity Rules
- Each book title in `books` can have multiple physical copies in `book_copies`.
- Each physical copy has a unique `callNumber` (e.g., `QA76.73 .D37 c.1`) and an optional scannable label generated for quick camera lookup.
- Borrowing a copy runs inside a **Firestore Transaction** that verifies `book_copies/{copyId}.status == 'available'`, sets it to `'borrowed'`, decrements `books/{bookId}.availableCopies`, and creates the `borrowings` record atomically.
- Returning a copy reverses availability atomically (unless marked `damaged` or `lost`) and logs the record in `returns` while preserving `borrowings` history.

---

## 4. Main Application Screens & Role Access

### Shared
1. **Login & Registration** – Secure Firebase Auth sign-in and account registration.
2. **Notifications & Settings** – View due-date/overdue alerts and manage profile/logout.

### Librarian / Administrator
3. **Librarian Dashboard** – Total books, available copies, active borrowings, overdue count.
4. **Book Catalog & Copy Management** – Add/edit books, manage categories, assign unique call numbers, and generate scannable labels per physical copy.
5. **Circulation (Borrow & Return + Mobile Scanner)** – Scan a copy's call-number label (or look up by call number), verify student eligibility, and process borrow/return transactions.
6. **Overdue & Student Management** – Monitor late returns and manage student records.

### Student / Library Member
7. **Book Catalog & Details** – Search/filter books and check real-time copy availability.
8. **My Borrowed Books & History** – View active due dates and past borrowing records.

### Library Manager
9. **Management Dashboard & Analytics** – Real-time circulation overview, popular books/categories.
10. **Reports & PDF Export** – Daily, weekly, and monthly borrowing/overdue reports.

---

## 5. Four-Member Group Contributions

| Member | Assigned Role | Responsibilities (Flutter + Firebase) |
| :--- | :--- | :--- |
| **Member 1** | Project Leader / Firebase Architect | Firebase Auth, Firestore schema & security rules, transaction logic, project coordination |
| **Member 2** | Flutter UI/UX Developer | Responsive theme, login/registration, role-based navigation, dashboard & book catalog UI |
| **Member 3** | Mobile Integration Developer | Call number generator & `mobile_scanner` integration, borrowing & returning Firestore transactions |
| **Member 4** | MIS / Documentation Developer | Analytics/reports, PDF export, FCM notifications, testing, concept paper & presentation |

---

## 6. Six-Week Development Timeline

| Week | Tasks | Deliverables |
| :--- | :--- | :--- |
| **1** | Planning, requirements, UI/UX wireframes | Approved concept paper & Figma designs |
| **2** | Firebase project setup, Auth, Firestore schema & Security Rules | Configured Firebase project & auth flow |
| **3** | Flutter theme, Login/Registration, Role Navigation, Book Catalog | Core mobile screens |
| **4** | Call number generator, `mobile_scanner` lookup, Borrow & Return transactions | Functional circulation workflow |
| **5** | FCM push notifications, Overdue monitoring, Reports & PDF export | Monitoring & reporting modules |
| **6** | Testing, debugging, documentation, video presentation | Final working prototype & demo |


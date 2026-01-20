const express = require('express');
const cors = require('cors');
const mysql = require('mysql2');
require('dotenv').config();
const multer = require('multer');
const path = require('path');

const app = express();
app.use(cors());
app.use(express.json());
app.use(express.urlencoded({ extended: true })); // مهم جداً
app.use('/uploads', express.static(path.join(__dirname, 'uploads')));

// Debug
app.use((req, res, next) => {
    console.log("REQ:", req.method, req.url);
    next();
});

const db = mysql.createPool({
    host: process.env.DB_HOST || 'localhost',
    user: process.env.DB_USER || 'root',
    password: process.env.DB_PASS || '0000',
    database: process.env.DB_NAME || 'university_db'
});

// Multer
const storage = multer.diskStorage({
    destination: (req, file, cb) => cb(null, 'uploads/'),
    filename: (req, file, cb) => cb(null, Date.now() + path.extname(file.originalname))
});
const upload = multer({ storage });

// Table
db.query(
  `CREATE TABLE IF NOT EXISTS books (
    id INT AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(255) NOT NULL,
    description TEXT,
    author VARCHAR(255),
    faculty VARCHAR(255),
    location VARCHAR(255),
    pdf_url VARCHAR(500),
    is_pdf TINYINT(1) DEFAULT 0,
    copies INT DEFAULT 1,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
  )`
);


// Add book
app.post('/api/books', upload.single('pdf'), (req, res) => {
    const { title, description, author, faculty, location, copies } = req.body;

    let pdfUrl = "";
    let isPdf = 0;
    if (req.file) {
        pdfUrl = `${req.protocol}://${req.get('host')}/uploads/${req.file.filename}`;
        isPdf = 1;
    }

    const sql = `
      INSERT INTO books (title, description, author, faculty, location, pdf_url, is_pdf, copies)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    `;

    db.query(
      sql,
      [title, description, author, faculty, location, pdfUrl, isPdf, copies || 1],
      (err, result) => {
        if (err) {
            console.log("MYSQL ERROR:", err);
            return res.status(500).json({ message: "Database error" });
        }
        res.json({ message: "Book added successfully" });
      }
    );
});





// List books
app.get('/api/books', (req, res) => {
  let search = req.query.search || "";
  let faculty = req.query.faculty || "";

  let sql = "SELECT * FROM books WHERE 1=1";

  if (faculty) {
    sql += ` AND faculty LIKE '%${faculty}%'`;
  }

  if (search) {
    sql += ` AND (title LIKE '%${search}%' 
              OR author LIKE '%${search}%' 
              OR faculty LIKE '%${search}%' 
              OR description LIKE '%${search}%')`;
  }

  db.query(sql, (err, result) => {
    res.json(result);
  });
});

app.get('/api/faculties', (req, res) => {
  const sql = "SELECT DISTINCT faculty FROM books WHERE faculty IS NOT NULL AND faculty != ''";

  db.query(sql, (err, result) => {
    if (err) {
      console.log(err);
      return res.status(500).json({ error: "Database error" });
    }

    res.json(result.map(r => r.faculty));
  });
});


// Edit book
app.put('/api/books/:id', upload.single('pdf'), (req, res) => {
  const bookId = req.params.id;
  const { title, description, author, faculty, location, copies } = req.body;

  let pdfUrl = "";
  let isPdf = 0;

  if (req.file) {
    pdfUrl = `${req.protocol}://${req.get('host')}/uploads/${req.file.filename}`;
    isPdf = 1;
  }

  let sql, params;
  if (req.file) {
    sql = `
      UPDATE books
      SET title = ?, description = ?, author = ?, faculty = ?, location = ?, pdf_url = ?, is_pdf = ?, copies = ?
      WHERE id = ?
    `;
    params = [title, description, author, faculty, location, pdfUrl, isPdf, copies || 1, bookId];
  } else {
    sql = `
      UPDATE books
      SET title = ?, description = ?, author = ?, faculty = ?, location = ?, copies = ?
      WHERE id = ?
    `;
    params = [title, description, author, faculty, location, copies || 1, bookId];
  }

  db.query(sql, params, (err, result) => {
    if (err) {
      console.log("MYSQL ERROR:", err);
      return res.status(500).json({ message: "Database error" });
    }
    res.json({ message: "Book updated successfully" });
  });
});


// Delete book
app.delete('/api/books/:id', (req, res) => {
  const bookId = req.params.id;

  const sql = "DELETE FROM books WHERE id = ?";
  db.query(sql, [bookId], (err, result) => {
    if (err) {
      console.log("MYSQL ERROR:", err);
      return res.status(500).json({ message: "Database error" });
    }

    if (result.affectedRows === 0) {
      return res.status(404).json({ message: "Book not found" });
    }

    res.json({ message: "Book deleted successfully" });
  });
});


// استعار كتاب
app.post('/api/borrow/:id', (req, res) => {
  const bookId = req.params.id;
  const { name, student_id, faculty } = req.body;

  // 1) تأكد في نسخ متاحة
  const checkSql = `SELECT copies FROM books WHERE id = ?`;
  db.query(checkSql, [bookId], (err, rows) => {
    if (err) {
      console.error("CHECK COPIES ERROR:", err);
      return res.status(500).json({ error: "Database error" });
    }

    if (rows.length === 0) {
      return res.status(404).json({ error: "الكتاب غير موجود" });
    }

    if (rows[0].copies <= 0) {
      return res.status(400).json({ error: "لا توجد نسخ متاحة" });
    }

    // 2) أنقص نسخة واحدة
    const updateSql = `UPDATE books SET copies = copies - 1 WHERE id = ? AND copies > 0`;
    db.query(updateSql, [bookId], (err2, result2) => {
      if (err2) {
        console.error("UPDATE COPIES ERROR:", err2);
        return res.status(500).json({ error: "Database error" });
      }

      if (result2.affectedRows === 0) {
        return res.status(400).json({ error: "لا توجد نسخ متاحة" });
      }

      // 3) سجّل الاستعارة في جدول borrowed_books
      const insertSql = `
        INSERT INTO borrowed_books (book_id, student_id, student_name, faculty)
        VALUES (?, ?, ?, ?)
      `;
      db.query(insertSql, [bookId, student_id, name, faculty], (err3, result3) => {
        if (err3) {
          console.error("INSERT BORROW ERROR:", err3);
          return res.status(500).json({ error: "Database error" });
        }

        return res.json({ message: "تم استعارة الكتاب بنجاح" });
      });
    });
  });
});


// إرجاع كتاب
app.post('/api/return/:id', (req, res) => {
  const bookId = req.params.id;
  const { student_id } = req.body;

  if (!student_id) {
    return res.status(400).json({ error: "student_id مطلوب" });
  }

  // 1) لقِ أقرب استعارة لنفس الطالب لسه ما اتقفلت
  const updateBorrowSql = `
    UPDATE borrowed_books
    SET returned_at = NOW()
    WHERE book_id = ? AND student_id = ? AND returned_at IS NULL
    ORDER BY borrowed_at ASC
    LIMIT 1
  `;

  db.query(updateBorrowSql, [bookId, student_id], (err, result) => {
    if (err) {
      console.error("RETURN UPDATE BORROW ERROR:", err);
      return res.status(500).json({ error: "Database error" });
    }

    if (result.affectedRows === 0) {
      return res.status(400).json({ error: "لا توجد استعارة نشطة لهذا الطالب" });
    }

    // 2) زوِّد نسخة في books.copies
    const updateCopiesSql = `
      UPDATE books
      SET copies = copies + 1
      WHERE id = ?
    `;

    db.query(updateCopiesSql, [bookId], (err2, result2) => {
      if (err2) {
        console.error("RETURN UPDATE COPIES ERROR:", err2);
        return res.status(500).json({ error: "Database error" });
      }

      res.json({ message: "تم إرجاع الكتاب بنجاح" });
    });
  });
});


// app.post('/api/borrow/:id', (req, res) => {
//     const bookId = req.params.id;
//     const { name, student_id } = req.body;

//     const sql = `
//       UPDATE books
//       SET copies = copies - 1,
//           is_borrowed = CASE WHEN copies = 1 THEN 1 ELSE 0 END,
//           borrower_name = ?,
//           borrower_id = ?
//       WHERE id = ? AND copies > 0
//     `;

//     db.query(sql, [name, student_id, bookId], (err, result) => {
//         if (err) return res.status(500).json({ error: "Database error" });
//         if (result.affectedRows === 0) return res.status(400).json({ error: "لا توجد نسخ متاحة" });
//         res.json({ message: "تم استعارة الكتاب بنجاح" });
//     });
// });

// app.post('/api/return/:id', (req, res) => {
//     const bookId = req.params.id;

//     const sql = `
//       UPDATE books
//       SET copies = copies + 1,
//           borrower_name = NULL,
//           borrower_id = NULL
//       WHERE id = ?
//     `;

//     db.query(sql, [bookId], (err, result) => {
//         if (err) return res.status(500).json({ error: "Database error" });
//         res.json({ message: "تم إرجاع الكتاب بنجاح" });
//     });
// });




const PORT = process.env.PORT || 5000;
app.listen(PORT, () => console.log("Server running on port " + PORT));

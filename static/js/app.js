// API base URL
const API_BASE = '/api/v1/articles';
const WRITE_API_KEY_STORAGE = 'writeApiKey';

// State management
let currentPage = {
    offset: 0,
    limit: 20,
    query: '',
    caseSensitive: false,
    rankByRelevance: false,
    isSearch: false,
    dateFrom: null,
    dateTo: null
};

// DOM elements
const searchForm = document.getElementById('searchForm');
const searchInput = document.getElementById('searchInput');
const searchButton = document.getElementById('searchButton');
const caseSensitiveCheckbox = document.getElementById('caseSensitiveCheckbox');
const rankByRelevanceCheckbox = document.getElementById('rankByRelevanceCheckbox');
const dateFromInput = document.getElementById('dateFrom');
const dateToInput = document.getElementById('dateTo');
const articleList = document.getElementById('articleList');
const articleDetail = document.getElementById('articleDetail');
const articleDetailContent = document.getElementById('articleDetailContent');
const loadingIndicator = document.getElementById('loadingIndicator');
const errorMessage = document.getElementById('errorMessage');
const pagination = document.getElementById('pagination');
const prevButton = document.getElementById('prevButton');
const nextButton = document.getElementById('nextButton');
const pageInfo = document.getElementById('pageInfo');
const darkModeToggle = document.getElementById('darkModeToggle');
const darkModeIcon = darkModeToggle?.querySelector('.dark-mode-icon');
const lightModeIcon = darkModeToggle?.querySelector('.light-mode-icon');
const apiKeyModal = document.getElementById('apiKeyModal');
const apiKeyInput = document.getElementById('apiKeyInput');
const apiKeyRemember = document.getElementById('apiKeyRemember');
const apiKeyConfirm = document.getElementById('apiKeyConfirm');
const apiKeyCancel = document.getElementById('apiKeyCancel');

// Article detail / edit state
let currentDetailArticle = null;
let editMode = null; // null | 'title' | 'content'
let editOriginalValue = null;

// API Client Functions

/**
 * Search articles by query with optional date range filtering and ranking
 */
async function searchArticles(query, limit = 20, offset = 0, caseSensitive = false, dateFrom = null, dateTo = null, rankByRelevance = false) {
    const params = new URLSearchParams();
    
    // Add query if provided
    if (query && query.trim()) {
        params.append('q', query.trim());
    }
    
    // Add date parameters if provided
    if (dateFrom) {
        params.append('date_from', dateFrom);
    }
    if (dateTo) {
        params.append('date_to', dateTo);
    }
    
    // Add pagination, case sensitivity, and ranking
    params.append('limit', limit.toString());
    params.append('offset', offset.toString());
    params.append('case_sensitive', caseSensitive.toString());
    params.append('rank_by_relevance', rankByRelevance.toString());
    
    const response = await fetch(`${API_BASE}/search?${params}`);
    
    if (!response.ok) {
        const error = await response.json().catch(() => ({ detail: 'Failed to search articles' }));
        throw new Error(error.detail || `HTTP error! status: ${response.status}`);
    }
    
    return await response.json();
}

/**
 * List articles with pagination
 */
async function listArticles(limit = 20, offset = 0) {
    const params = new URLSearchParams({
        limit: limit.toString(),
        offset: offset.toString()
    });
    
    const response = await fetch(`${API_BASE}?${params}`);
    
    if (!response.ok) {
        const error = await response.json().catch(() => ({ detail: 'Failed to list articles' }));
        throw new Error(error.detail || `HTTP error! status: ${response.status}`);
    }
    
    return await response.json();
}

/**
 * Get article by hash key
 */
async function getArticle(hashKey) {
    const response = await fetch(`${API_BASE}/${hashKey}`);
    
    if (!response.ok) {
        const error = await response.json().catch(() => ({ detail: 'Article not found' }));
        throw new Error(error.detail || `HTTP error! status: ${response.status}`);
    }
    
    return await response.json();
}

/**
 * Update article (title and/or content) via PATCH
 */
async function updateArticle(hashKey, payload, apiKey) {
    const response = await fetch(`${API_BASE}/${hashKey}`, {
        method: 'PATCH',
        headers: {
            'Content-Type': 'application/json',
            'Authorization': `Bearer ${apiKey}`,
        },
        body: JSON.stringify(payload),
    });

    if (!response.ok) {
        const error = await response.json().catch(() => ({ detail: 'Failed to update article' }));
        const err = new Error(
            typeof error.detail === 'string' ? error.detail : 'Failed to update article'
        );
        err.status = response.status;
        throw err;
    }

    return await response.json();
}

/**
 * Clear stored write API key (session)
 */
function clearWriteApiKey() {
    sessionStorage.removeItem(WRITE_API_KEY_STORAGE);
}

/**
 * Prompt for write API key via modal; optionally store in sessionStorage
 */
function promptWriteApiKey() {
    return new Promise((resolve, reject) => {
        const stored = sessionStorage.getItem(WRITE_API_KEY_STORAGE);
        if (stored) {
            resolve(stored);
            return;
        }

        if (!apiKeyModal || !apiKeyInput) {
            reject(new Error('API key modal not available'));
            return;
        }

        apiKeyInput.value = '';
        if (apiKeyRemember) apiKeyRemember.checked = false;
        apiKeyModal.style.display = 'flex';

        const onConfirm = () => {
            const key = apiKeyInput.value.trim();
            if (!key) {
                apiKeyInput.focus();
                return;
            }
            if (apiKeyRemember?.checked) {
                sessionStorage.setItem(WRITE_API_KEY_STORAGE, key);
            }
            cleanup();
            resolve(key);
        };

        const onCancel = () => {
            cleanup();
            reject(new Error('API key required to edit'));
        };

        const onKeyDown = (e) => {
            if (e.key === 'Enter') {
                e.preventDefault();
                onConfirm();
            } else if (e.key === 'Escape') {
                e.preventDefault();
                e.stopPropagation();
                onCancel();
            }
        };

        const cleanup = () => {
            apiKeyModal.style.display = 'none';
            apiKeyConfirm?.removeEventListener('click', onConfirm);
            apiKeyCancel?.removeEventListener('click', onCancel);
            apiKeyInput?.removeEventListener('keydown', onKeyDown);
        };

        apiKeyConfirm?.addEventListener('click', onConfirm);
        apiKeyCancel?.addEventListener('click', onCancel);
        apiKeyInput.addEventListener('keydown', onKeyDown);
        apiKeyInput.focus();
    });
}

/**
 * Get write API key (session or prompt)
 */
async function getWriteApiKey() {
    return promptWriteApiKey();
}

// Content Formatting

/**
 * Format article content by converting "/n" to actual newlines
 * (Kept for backward compatibility and preview text)
 */
function formatArticleContent(content) {
    if (!content) return '';
    // Replace "/n" with actual newline character
    return content.replace(/\/n/g, '\n');
}

/**
 * Render markdown content to HTML with security sanitization
 * Converts "/n" to newlines, parses markdown, and sanitizes HTML
 */
function renderMarkdown(content) {
    if (!content) return '';
    
    try {
        // Step 1: Convert "/n" to actual newlines
        const contentWithNewlines = formatArticleContent(content);
        
        // Step 2: Parse markdown to HTML
        // Check if marked is available (from CDN)
        if (typeof marked === 'undefined') {
            console.warn('marked.js not loaded, falling back to plain text');
            return escapeHtml(contentWithNewlines);
        }
        
        const html = marked.parse(contentWithNewlines);
        
        // Step 3: Sanitize HTML to prevent XSS attacks
        // Check if DOMPurify is available (from CDN)
        if (typeof DOMPurify === 'undefined') {
            console.warn('DOMPurify not loaded, HTML not sanitized');
            return html;
        }
        
        return DOMPurify.sanitize(html);
    } catch (error) {
        console.error('Error rendering markdown:', error);
        // Fallback to plain text on error
        return escapeHtml(formatArticleContent(content));
    }
}

/**
 * Strip markdown syntax for plain text preview
 */
function stripMarkdown(content) {
    if (!content) return '';
    
    // First convert "/n" to newlines
    let text = formatArticleContent(content);
    
    // Remove markdown syntax patterns
    // Headers
    text = text.replace(/^#{1,6}\s+/gm, '');
    // Bold/italic
    text = text.replace(/\*\*([^*]+)\*\*/g, '$1');
    text = text.replace(/\*([^*]+)\*/g, '$1');
    text = text.replace(/__([^_]+)__/g, '$1');
    text = text.replace(/_([^_]+)_/g, '$1');
    // Links
    text = text.replace(/\[([^\]]+)\]\([^\)]+\)/g, '$1');
    // Images
    text = text.replace(/!\[([^\]]*)\]\([^\)]+\)/g, '');
    // Code blocks
    text = text.replace(/```[\s\S]*?```/g, '');
    // Inline code
    text = text.replace(/`([^`]+)`/g, '$1');
    // Lists
    text = text.replace(/^[\*\-\+]\s+/gm, '');
    text = text.replace(/^\d+\.\s+/gm, '');
    // Blockquotes
    text = text.replace(/^>\s+/gm, '');
    // Horizontal rules
    text = text.replace(/^[-*_]{3,}$/gm, '');
    // Strikethrough
    text = text.replace(/~~([^~]+)~~/g, '$1');
    
    return text.trim();
}

/**
 * Format date for display
 */
function formatDate(dateString) {
    const date = new Date(dateString);
    return date.toLocaleString('en-US', {
        year: 'numeric',
        month: 'short',
        day: 'numeric',
        hour: '2-digit',
        minute: '2-digit'
    });
}

// UI Functions

/**
 * Show loading indicator
 */
function showLoading() {
    loadingIndicator.style.display = 'flex';
    errorMessage.style.display = 'none';
    articleList.innerHTML = '';
}

/**
 * Hide loading indicator
 */
function hideLoading() {
    loadingIndicator.style.display = 'none';
}

/**
 * Show error message
 */
function showError(message) {
    errorMessage.textContent = message;
    errorMessage.style.display = 'block';
    hideLoading();
}

/**
 * Hide error message
 */
function hideError() {
    errorMessage.style.display = 'none';
}

/**
 * Render article cards
 */
function renderArticles(articles) {
    if (articles.length === 0) {
        articleList.innerHTML = '<p style="text-align: center; color: var(--text-secondary); column-span: all; padding: 2rem;">No articles found.</p>';
        return;
    }
    
    articleList.innerHTML = articles.map(article => {
        // Get highlighted text
        const highlighted = highlightArticle(article);
        // Truncate content for preview (strip HTML tags for length calculation)
        const plainContent = truncateContent(article.content, 150);
        // Apply highlighting to truncated content (simplified - highlight full content then truncate HTML)
        let previewContent = plainContent;
        if (article.match_info && article.match_info.content_matches && article.match_info.content_matches.length > 0) {
            // For preview, we'll highlight the full content and then truncate
            // This is a simplification - ideally we'd truncate then highlight
            const fullHighlighted = highlightText(article.content, article.match_info.content_matches);
            // Create a temporary element to extract text and truncate
            const tempDiv = document.createElement('div');
            tempDiv.innerHTML = fullHighlighted;
            const textContent = tempDiv.textContent || tempDiv.innerText || '';
            if (textContent.length > 150) {
                previewContent = textContent.substring(0, 150) + '...';
                // Try to preserve some highlighting in preview (simplified approach)
                previewContent = highlightText(previewContent, 
                    article.match_info.content_matches.filter(m => m[0] < 150));
            } else {
                previewContent = fullHighlighted;
            }
        } else {
            previewContent = escapeHtml(plainContent);
        }
        
        return `
        <div class="article-card" data-hash-key="${article.hash_key}">
            <h3 class="article-card-title">${highlighted.title}</h3>
            <div class="article-card-meta">
                <div><strong>Published:</strong> ${formatDate(article.publisheddate)}</div>
                <div><a href="${escapeHtml(article.url)}" target="_blank" rel="noopener noreferrer" class="article-card-url">${escapeHtml(article.url)}</a></div>
            </div>
            <div class="article-card-content-preview">${previewContent}</div>
        </div>
    `;
    }).join('');
    
    // Add click handlers to article cards
    document.querySelectorAll('.article-card').forEach(card => {
        card.addEventListener('click', async (e) => {
            // Don't open detail if clicking on a link
            if (e.target.tagName === 'A') return;
            
            const hashKey = card.dataset.hashKey;
            await showArticleDetail(hashKey);
        });
    });
}

/**
 * Close article detail view and restore article list
 */
function showDetailStatus(message, type = 'info') {
    let statusEl = articleDetailContent.querySelector('.article-detail-status');
    if (!statusEl) {
        statusEl = document.createElement('div');
        statusEl.className = 'article-detail-status';
        const insertAfter = articleDetailContent.querySelector('.article-edit-toolbar')
            || articleDetailContent.querySelector('.close-button');
        if (insertAfter?.nextSibling) {
            articleDetailContent.insertBefore(statusEl, insertAfter.nextSibling);
        } else {
            articleDetailContent.appendChild(statusEl);
        }
    }
    statusEl.className = `article-detail-status article-detail-status-${type}`;
    statusEl.textContent = message;
}

function clearDetailStatus() {
    const statusEl = articleDetailContent.querySelector('.article-detail-status');
    if (statusEl) statusEl.remove();
}

function closeArticleDetail() {
    if (apiKeyModal?.style.display === 'flex') return;
    editMode = null;
    editOriginalValue = null;
    currentDetailArticle = null;
    articleDetail.style.display = 'none';
    loadArticles();
}

/**
 * Show article detail view
 */
function renderArticleDetailRead(article) {
    editMode = null;
    editOriginalValue = null;
    articleDetailContent.innerHTML = '';

    let highlightedTitle = escapeHtml(article.title);
    let highlightedContent = article.content;

    if (article.match_info) {
        const highlighted = highlightArticle(article);
        highlightedTitle = highlighted.title;
        highlightedContent = highlighted.content;
    }

    const renderedMarkdown = renderMarkdown(highlightedContent);

    const closeBtn = document.createElement('button');
    closeBtn.className = 'close-button';
    closeBtn.setAttribute('aria-label', 'Close');
    closeBtn.textContent = '×';
    closeBtn.addEventListener('click', closeArticleDetail);

    const toolbar = document.createElement('div');
    toolbar.className = 'article-edit-toolbar';
    toolbar.innerHTML = `
        <button type="button" class="edit-button" data-edit-field="title">Edit title</button>
        <button type="button" class="edit-button" data-edit-field="content">Edit content</button>
    `;
    toolbar.querySelectorAll('[data-edit-field]').forEach((btn) => {
        btn.addEventListener('click', () => startEdit(btn.dataset.editField));
    });

    const titleEl = document.createElement('h2');
    titleEl.className = 'article-detail-title';
    titleEl.innerHTML = highlightedTitle;

    const metaEl = document.createElement('div');
    metaEl.className = 'article-detail-meta';
    const updatedLine = article.updated_at
        ? `<div><strong>Updated:</strong> ${formatDate(article.updated_at)}</div>`
        : '';
    metaEl.innerHTML = `
        <div><strong>Published:</strong> ${formatDate(article.publisheddate)}</div>
        <div><strong>URL:</strong> <a href="${escapeHtml(article.url)}" target="_blank" rel="noopener noreferrer" class="article-detail-url">${escapeHtml(article.url)}</a></div>
        <div><strong>Hash Key:</strong> <code>${escapeHtml(article.hash_key)}</code></div>
        ${updatedLine}
    `;

    const contentEl = document.createElement('div');
    contentEl.className = 'article-detail-content-text markdown-content';
    contentEl.innerHTML = renderedMarkdown;

    articleDetailContent.appendChild(closeBtn);
    articleDetailContent.appendChild(toolbar);
    articleDetailContent.appendChild(titleEl);
    articleDetailContent.appendChild(metaEl);
    articleDetailContent.appendChild(contentEl);
}

async function startEdit(field) {
    if (!currentDetailArticle || editMode) return;
    try {
        const apiKey = await getWriteApiKey();
        enterEditMode(currentDetailArticle, field, apiKey);
    } catch {
        // User cancelled API key prompt
    }
}

function enterEditMode(article, field, apiKey) {
    editMode = field;
    editOriginalValue = field === 'title' ? article.title : article.content;
    articleDetailContent.innerHTML = '';

    const closeBtn = document.createElement('button');
    closeBtn.className = 'close-button';
    closeBtn.setAttribute('aria-label', 'Close');
    closeBtn.textContent = '×';
    closeBtn.addEventListener('click', closeArticleDetail);

    const heading = document.createElement('h2');
    heading.className = 'article-detail-title';
    heading.textContent = field === 'title' ? 'Edit title' : 'Edit content';

    const metaEl = document.createElement('div');
    metaEl.className = 'article-detail-meta';
    metaEl.innerHTML = `<div><strong>Hash Key:</strong> <code>${escapeHtml(article.hash_key)}</code></div>`;

    let editorEl;
    if (field === 'title') {
        editorEl = document.createElement('input');
        editorEl.type = 'text';
        editorEl.className = 'article-edit-input';
        editorEl.value = editOriginalValue;
    } else {
        editorEl = document.createElement('textarea');
        editorEl.className = 'article-edit-textarea';
        editorEl.value = editOriginalValue;
    }

    const actions = document.createElement('div');
    actions.className = 'edit-actions';
    const saveBtn = document.createElement('button');
    saveBtn.type = 'button';
    saveBtn.className = 'edit-button';
    saveBtn.textContent = 'Save';
    saveBtn.addEventListener('click', () => saveEdit(article, field, apiKey, editorEl));
    const cancelBtn = document.createElement('button');
    cancelBtn.type = 'button';
    cancelBtn.className = 'edit-button edit-button-secondary';
    cancelBtn.textContent = 'Cancel';
    cancelBtn.addEventListener('click', cancelEditMode);
    actions.appendChild(saveBtn);
    actions.appendChild(cancelBtn);

    articleDetailContent.appendChild(closeBtn);
    articleDetailContent.appendChild(heading);
    articleDetailContent.appendChild(metaEl);
    articleDetailContent.appendChild(editorEl);
    articleDetailContent.appendChild(actions);
    editorEl.focus();
    if (field === 'content') {
        editorEl.setSelectionRange(editorEl.value.length, editorEl.value.length);
    }
}

async function saveEdit(article, field, apiKey, editorEl) {
    const updatedValue = editorEl.value;
    if (updatedValue === editOriginalValue) {
        editMode = null;
        editOriginalValue = null;
        renderArticleDetailRead(currentDetailArticle);
        showDetailStatus('No changes detected. Nothing to update.', 'info');
        setTimeout(clearDetailStatus, 4000);
        return;
    }
    const fieldLabel = field === 'title' ? 'title' : 'content';
    if (!window.confirm(`Update ${fieldLabel}?`)) return;

    const saveBtn = articleDetailContent.querySelector('.edit-actions .edit-button:not(.edit-button-secondary)');
    if (saveBtn) {
        saveBtn.disabled = true;
        saveBtn.textContent = 'Saving...';
    }
    try {
        const payload = field === 'title' ? { title: updatedValue } : { content: updatedValue };
        const updated = await updateArticle(article.hash_key, payload, apiKey);
        currentDetailArticle = updated;
        editMode = null;
        editOriginalValue = null;
        renderArticleDetailRead(updated);
        showDetailStatus(`Successfully updated ${fieldLabel}.`, 'success');
        setTimeout(clearDetailStatus, 4000);
    } catch (error) {
        if (saveBtn) {
            saveBtn.disabled = false;
            saveBtn.textContent = 'Save';
        }
        if (error.status === 401) {
            clearWriteApiKey();
            try {
                const newKey = await getWriteApiKey();
                await saveEdit(article, field, newKey, editorEl);
            } catch {
                renderArticleDetailRead(currentDetailArticle);
            }
            return;
        }
        showDetailStatus(`Failed to update: ${error.message}`, 'error');
    }
}

function cancelEditMode() {
    if (!editMode || !currentDetailArticle) return false;
    editMode = null;
    editOriginalValue = null;
    renderArticleDetailRead(currentDetailArticle);
    return true;
}

async function showArticleDetail(hashKey) {
    showLoading();
    articleDetail.style.display = 'flex';
    articleDetailContent.innerHTML = '';
    editMode = null;
    editOriginalValue = null;

    try {
        const article = await getArticle(hashKey);
        currentDetailArticle = article;
        renderArticleDetailRead(article);
        hideLoading();
    } catch (error) {
        hideLoading();
        showError(`Failed to load article: ${error.message}`);
        setTimeout(() => {
            closeArticleDetail();
        }, 3000);
    }
}

/**
 * Update pagination controls
 */
function updatePagination(articles, hasMore) {
    if (articles.length === 0 && currentPage.offset === 0) {
        pagination.style.display = 'none';
        return;
    }
    
    pagination.style.display = 'flex';
    
    const startItem = currentPage.offset + 1;
    const endItem = currentPage.offset + articles.length;
    const totalItems = hasMore ? `${endItem}+` : endItem;
    
    pageInfo.textContent = `Showing ${startItem}-${endItem}${hasMore ? ' (more available)' : ''}`;
    
    prevButton.disabled = currentPage.offset === 0;
    nextButton.disabled = !hasMore && articles.length < currentPage.limit;
}

/**
 * Load articles (search or list)
 */
async function loadArticles() {
    showLoading();
    hideError();
    
    try {
        let articles;
        
        // Use search if there's a text query OR date filters
        const hasTextQuery = currentPage.isSearch && currentPage.query.trim();
        const hasDateFilter = currentPage.dateFrom || currentPage.dateTo;
        
        if (hasTextQuery || hasDateFilter) {
            articles = await searchArticles(
                currentPage.query || null,
                currentPage.limit,
                currentPage.offset,
                currentPage.caseSensitive,
                currentPage.dateFrom,
                currentPage.dateTo,
                currentPage.rankByRelevance
            );
        } else {
            articles = await listArticles(currentPage.limit, currentPage.offset);
        }
        
        renderArticles(articles);
        updatePagination(articles, articles.length === currentPage.limit);
        hideLoading();
    } catch (error) {
        showError(`Error: ${error.message}`);
    }
}

/**
 * Reset to first page and reload
 */
function resetAndLoad() {
    currentPage.offset = 0;
    loadArticles();
}

/**
 * Truncate content for preview (strips markdown for clean text preview)
 */
function truncateContent(content, maxLength) {
    if (!content) return '';
    // Strip markdown syntax for clean preview text
    const plainText = stripMarkdown(content);
    if (plainText.length <= maxLength) return plainText;
    return plainText.substring(0, maxLength) + '...';
}

/**
 * Escape HTML to prevent XSS
 */
function escapeHtml(text) {
    const div = document.createElement('div');
    div.textContent = text;
    return div.innerHTML;
}

/**
 * Highlight matched text in a string based on match information
 * 
 * @param {string} text - The original text to highlight
 * @param {Array} matches - Array of [start, end, term, matchType] tuples
 * @returns {string} - HTML string with <mark> tags around matches
 */
function highlightText(text, matches) {
    if (!matches || matches.length === 0) {
        return escapeHtml(text);
    }
    
    // Sort matches by start position (descending) to process from end to start
    // This prevents index shifting when inserting HTML
    const sortedMatches = [...matches].sort((a, b) => b[0] - a[0]);
    
    let result = text;
    
    for (const [start, end, term, matchType] of sortedMatches) {
        const before = result.substring(0, start);
        const match = result.substring(start, end);
        const after = result.substring(end);
        
        // Escape the match text and wrap in <mark> tag
        const escapedMatch = escapeHtml(match);
        const highlighted = `<mark class="search-match search-match-${matchType}">${escapedMatch}</mark>`;
        
        result = before + highlighted + after;
    }
    
    return result;
}

/**
 * Highlight matches in article title and content
 * 
 * @param {Object} article - Article object with match_info
 * @returns {Object} - Object with highlighted title and content
 */
function highlightArticle(article) {
    let highlightedTitle = escapeHtml(article.title);
    let highlightedContent = escapeHtml(article.content);
    
    if (article.match_info) {
        if (article.match_info.title_matches && article.match_info.title_matches.length > 0) {
            highlightedTitle = highlightText(article.title, article.match_info.title_matches);
        }
        if (article.match_info.content_matches && article.match_info.content_matches.length > 0) {
            highlightedContent = highlightText(article.content, article.match_info.content_matches);
        }
    }
    
    return {
        title: highlightedTitle,
        content: highlightedContent
    }
}

// Event Handlers

/**
 * Handle search form submission
 */
searchForm.addEventListener('submit', (e) => {
    e.preventDefault();
    
    const query = searchInput.value.trim();
    const dateFrom = dateFromInput.value || null;
    const dateTo = dateToInput.value || null;
    
    // Validate date range
    if (dateFrom && dateTo && dateFrom > dateTo) {
        showError('From Date must be less than or equal to To Date');
        return;
    }
    
    currentPage.query = query;
    currentPage.isSearch = query.length > 0 || dateFrom || dateTo;
    currentPage.caseSensitive = caseSensitiveCheckbox.checked;
    currentPage.rankByRelevance = rankByRelevanceCheckbox.checked;
    currentPage.dateFrom = dateFrom;
    currentPage.dateTo = dateTo;
    
    resetAndLoad();
});

/**
 * Handle case sensitivity checkbox change
 */
caseSensitiveCheckbox.addEventListener('change', () => {
    const hasTextQuery = currentPage.isSearch && currentPage.query.trim();
    const hasDateFilter = currentPage.dateFrom || currentPage.dateTo;
    
    if (hasTextQuery || hasDateFilter) {
        currentPage.caseSensitive = caseSensitiveCheckbox.checked;
        resetAndLoad();
    }
});

/**
 * Handle rank by relevance checkbox change
 */
rankByRelevanceCheckbox.addEventListener('change', () => {
    const hasTextQuery = currentPage.isSearch && currentPage.query.trim();
    const hasDateFilter = currentPage.dateFrom || currentPage.dateTo;
    
    if (hasTextQuery || hasDateFilter) {
        currentPage.rankByRelevance = rankByRelevanceCheckbox.checked;
        resetAndLoad();
    }
});

/**
 * Handle pagination previous button
 */
prevButton.addEventListener('click', () => {
    if (currentPage.offset > 0) {
        currentPage.offset = Math.max(0, currentPage.offset - currentPage.limit);
        loadArticles();
    }
});

/**
 * Handle pagination next button
 */
nextButton.addEventListener('click', () => {
    currentPage.offset += currentPage.limit;
    loadArticles();
});

/**
 * Handle clicking outside article detail to close
 */
articleDetail.addEventListener('click', (e) => {
    if (e.target === articleDetail) {
        if (editMode) {
            cancelEditMode();
            return;
        }
        closeArticleDetail();
    }
});

/**
 * Handle escape key to close detail or cancel edit
 */
document.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape') return;
    if (apiKeyModal?.style.display === 'flex') return;
    if (articleDetail.style.display !== 'flex') return;
    if (editMode && cancelEditMode()) return;
    closeArticleDetail();
});

// Dark Mode Functions

/**
 * Check if dark mode is enabled
 */
function isDarkMode() {
    return document.documentElement.getAttribute('data-theme') === 'dark';
}

/**
 * Enable dark mode
 */
function enableDarkMode() {
    document.documentElement.setAttribute('data-theme', 'dark');
    localStorage.setItem('darkMode', 'enabled');
    if (darkModeIcon && lightModeIcon) {
        darkModeIcon.style.display = 'none';
        lightModeIcon.style.display = 'inline-block';
    }
}

/**
 * Disable dark mode
 */
function disableDarkMode() {
    document.documentElement.setAttribute('data-theme', 'light');
    localStorage.setItem('darkMode', 'disabled');
    if (darkModeIcon && lightModeIcon) {
        darkModeIcon.style.display = 'inline-block';
        lightModeIcon.style.display = 'none';
    }
}

/**
 * Toggle dark mode
 */
function toggleDarkMode() {
    if (isDarkMode()) {
        disableDarkMode();
    } else {
        enableDarkMode();
    }
}

/**
 * Initialize dark mode from localStorage
 */
function initializeDarkMode() {
    const savedTheme = localStorage.getItem('darkMode');
    if (savedTheme === 'enabled') {
        enableDarkMode();
    } else {
        disableDarkMode();
    }
}

// Initialize: Load articles and dark mode on page load
document.addEventListener('DOMContentLoaded', () => {
    initializeDarkMode();
    loadArticles();
    
    // Add event listener to dark mode toggle button
    if (darkModeToggle) {
        darkModeToggle.addEventListener('click', toggleDarkMode);
    }
});
